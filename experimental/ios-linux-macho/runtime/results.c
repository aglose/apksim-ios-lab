// What the tests of this process have come to: the counts and the JUnit report (--junit). Tests.m and Results.m say it as it happens, and it is
// here so that a run that ends in the middle of a test, however it ends, leaves what it knew until then. finish() in main.c asks for that from a
// crash handler too: nothing that apx_report_write() does takes a lock or memory.
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include "host.h"

typedef struct Issue {
  struct Issue *_Atomic next;
  char xml[];
} Issue;
struct ApxCase {
  ApxCase *_Atomic next;
  ApxCase *outer;
  char *cls, *name, *skipped;
  double start, seconds;
  bool ended;
  Issue *_Atomic issues;
  atomic_int errors, failures;
};
static int file = -1;
static char *suite, *where, *part;  // the report is written into `part`, and gets its name when it is whole
static double started;
static ApxCase *_Atomic done, *_Atomic running;
static atomic_bool written, complete;
static pthread_t writer;
static atomic_bool writer_known;

static void *grown(size_t size) { return calloc(1, size) ?: (apx_fail(1, "out of memory"), NULL); }
int apx_report_to(const char *path, const char *name) {
  started = apx_now();
  suite = strdup(name);
  if (!path) return 0;
  // Now, so that a path that is wrong is known before the tests, and no old report stays if these are killed.
  struct stat st;
  bool there = !stat(path, &st);
  where = there ? realpath(path, NULL) : strdup(path);  // what a link leads to
  if ((!there || S_ISREG(st.st_mode)) && where && asprintf(&part, "%s.part", where) >= 0) {
    file = open(part, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
    if (file >= 0 && !there) {  // the tests may change the working folder
      char *whole = realpath(part, NULL);
      if (whole) { part = whole; where = strndup(whole, strlen(whole) - 5); }
    }
    if (file >= 0 && !unlink(where)) return 0;
    if (file >= 0 && errno == ENOENT) return 0;
    if (file >= 0) { close(file); unlink(part); }
  }
  part = NULL;  // a pipe, a device, or a folder that takes no new file
  file = open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
  return file < 0 ? errno : 0;
}
ApxCase *apx_report_begin(const char *cls, const char *name) {
  ApxCase *c = grown(sizeof *c);
  c->cls = strdup(cls);
  c->name = strdup(name);
  c->start = apx_now();
  c->outer = atomic_load(&running);
  atomic_store(&running, c);
  return c;
}
void apx_report_issue(ApxCase *c, int error, const char *xml) {
  size_t n = strlen(xml) + 1;
  Issue *i = grown(sizeof *i + n);
  memcpy(i->xml, xml, n);
  atomic_fetch_add(error ? &c->errors : &c->failures, 1);
  Issue *_Atomic *at = &c->issues;
  for (Issue *none = NULL; !atomic_compare_exchange_strong(at, &none, i); none = NULL) at = &atomic_load(at)->next;
}
void apx_report_end(ApxCase *c, double seconds, const char *skipped, int keep) {
  c->seconds = seconds;
  c->ended = true;
  c->skipped = skipped ? strdup(skipped) : NULL;
  if (keep) {
    ApxCase *_Atomic *at = &done;
    while (atomic_load(at)) at = &atomic_load(at)->next;
    atomic_store(at, c);
  }
  atomic_store(&running, c->outer);
}
int apx_report_running(void) { return atomic_load(&running) != NULL; }

static char out[4096];
static size_t used;
static bool failed;
static void flush(void) {
  for (size_t at = 0; at < used && !failed;) {
    ssize_t n = write(file, out + at, used - at);
    if (n > 0) at += (size_t)n;
    else if (errno != EINTR) failed = true;
  }
  used = 0;
}
static void put(const char *s) {
  for (; *s; s++) {
    if (used == sizeof out) flush();
    out[used++] = *s;
  }
}
static void put_escaped(const char *s) {
  for (; *s; s++) {
    char one[2] = {(unsigned char)*s < 32 ? ' ' : *s, 0};
    put(*s == '&' ? "&amp;" : *s == '<' ? "&lt;" : *s == '>' ? "&gt;" : *s == '"' ? "&quot;" : one);
  }
}
static void put_case(const ApxCase *c, const char *ended) {
  char text[64];
  put("  <testcase classname=\""), put(c->cls), put("\" name=\""), put(c->name);
  snprintf(text, sizeof text, "\" time=\"%.6f\">", c->ended ? c->seconds : apx_now() - c->start);
  put(text);
  for (Issue *i = atomic_load(&c->issues); i; i = atomic_load(&i->next)) put(i->xml);
  if (ended) put("<error message=\"The run ended in this test: "), put_escaped(ended), put("\"/>");
  else if (c->skipped && !atomic_load(&c->issues)) put("<skipped message=\""), put(c->skipped), put("\"/>");
  put("</testcase>\n");
}
// Up to `tail`: tests go on to end while another thread writes this.
static bool within(const ApxCase *c, const ApxCase *tail) {
  for (const ApxCase *d = tail ? atomic_load(&done) : NULL; d; d = d == tail ? NULL : atomic_load(&d->next)) if (d == c) return true;
  return false;
}
// Once, whoever comes first; anybody else waits for it, as the process may end after this. ended: why it ends before its tests did, or NULL.
int apx_report_write(const char *ended) {
  if (file < 0) return 1;
  if (atomic_exchange(&written, true)) {
    if (atomic_load(&writer_known) && pthread_equal(writer, pthread_self())) return 1;  // a signal in the middle of it
    for (int i = 0; i < 500 && !atomic_load(&complete); i++) nanosleep(&(struct timespec){.tv_nsec = 10000000}, NULL);
    return 1;
  }
  writer = pthread_self();
  atomic_store(&writer_known, true);
  // What has ended by now, and what runs: a test that ends between the two looks is in one of them, and not in both.
  const ApxCase *last, *tail;
  do {
    last = atomic_load(&running), tail = NULL;
    for (const ApxCase *c = atomic_load(&done); c; c = atomic_load(&c->next)) tail = c;
  } while (last != atomic_load(&running));
  static ApxCase run = {.name = "the run"};  // before the first test, or after the last one
  run.cls = suite;
  run.start = started;
  if (!last) last = &run;
  while (last && within(last, tail)) last = last->outer ?: &run;
  if (!ended) last = NULL;
  unsigned tests = 0, failures = 0, errors = 0, skipped = 0;
  for (const ApxCase *c = tail ? atomic_load(&done) : NULL; c; c = c == tail ? NULL : atomic_load(&c->next)) {
    tests++;
    if (atomic_load(&c->errors)) errors++;
    else if (atomic_load(&c->failures)) failures++;
    else skipped += c->skipped != NULL;
  }
  if (last) tests++, errors++;
  // The classes and suites around it have not ended either. They count as at their end: when something went wrong in them.
  for (const ApxCase *c = last ? last->outer : NULL; c; c = c->outer) {
    if (!atomic_load(&c->issues)) continue;
    tests++;
    if (atomic_load(&c->errors)) errors++;
    else failures++;
  }
  put("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<testsuite name=\""), put_escaped(suite);
  char text[160];
  snprintf(text, sizeof text, "\" tests=\"%u\" failures=\"%u\" errors=\"%u\" skipped=\"%u\" time=\"%.6f\">\n", tests, failures, errors, skipped, apx_now() - started);
  put(text);
  for (const ApxCase *c = tail ? atomic_load(&done) : NULL; c; c = c == tail ? NULL : atomic_load(&c->next)) put_case(c, NULL);
  if (last) put_case(last, ended);
  for (const ApxCase *c = last ? last->outer : NULL; c; c = c->outer) if (atomic_load(&c->issues)) put_case(c, NULL);
  put("</testsuite>\n");
  flush();
  if (part && !failed) failed = rename(part, where) != 0;
  atomic_store(&complete, true);
  if (failed) dprintf(2, "XCTest: cannot write %s\n", where);
  return !failed;
}
