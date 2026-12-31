// tests/results.py: tests that end while another thread writes the report, as --timeout does. What the report says has to be whole.
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
#include "host.h"

double apx_now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (double)t.tv_sec + (double)t.tv_nsec / 1e9; }
void apx_fail(int code, const char *format, ...) { (void)format; _exit(code); }
static void *write_it(void *why) { apx_report_write(why); return NULL; }
static void *run_tests(void *arg) {
  (void)arg;
  ApxCase *class = apx_report_begin("Class", "class fixtures");
  apx_report_issue(class, 0, "<failure message=\"in the class\"/>");
  for (int i = 0; i < 20000; i++) {
    char name[20];
    snprintf(name, sizeof name, "%d", i);
    ApxCase *c = apx_report_begin("Class", name);
    if (i % 3 == 0) apx_report_issue(c, 0, "<failure message=\"no\"/>");
    apx_report_end(c, 0, NULL, 1);
  }
  for (;;) pause();
}
int main(int argc, char **argv) {
  if (argc != 3 || apx_report_to(argv[1], "All")) return 1;
  pthread_t t, w;
  pthread_create(&t, NULL, run_tests, NULL);
  usleep((useconds_t)atoi(argv[2]));
  pthread_create(&w, NULL, write_it, "first");
  usleep(50);
  apx_report_write("second");  // as a second thread that crashes: the process ends as soon as this returns
  _exit(0);
}
