// What C++ code needs of the system beyond libc.c: exit handlers, thread_local destructors, dyld's list of images, wide
// characters and the functions that take a locale. libc++ and libc++abi are a dylib of their own (build.py cxx), which
// macho.c loads for the apps that link it.
#undef _FORTIFY_SOURCE
#include "host.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <langinfo.h>
#include <limits.h>
#include <linux/futex.h>
#include <locale.h>
#include <math.h>
#include <nl_types.h>
#include <stdarg.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>
#include <wchar.h>
#include <wctype.h>

// ---- Exit handlers ----
typedef struct Handler { struct Handler *next; void (*fn)(void *); void *arg; const void *dso; } Handler;
static Handler *handlers;
static __thread Handler *thread_handlers;  // destructors of the thread's thread_local objects
static pthread_mutex_t handler_lock = PTHREAD_MUTEX_INITIALIZER;
static Handler *handler(Handler *next, void (*fn)(void *), void *arg, const void *dso) {
  Handler *h = malloc(sizeof *h);
  if (!h) apx_fail(134, "out of memory for an exit handler");
  *h = (Handler){next, fn, arg, dso};
  return h;
}
static int cxa_atexit(void (*fn)(void *), void *arg, const void *dso) {
  pthread_mutex_lock(&handler_lock);
  handlers = handler(handlers, fn, arg, dso);
  pthread_mutex_unlock(&handler_lock);
  return 0;
}
static int sh_atexit(void (*fn)(void)) { return cxa_atexit((void (*)(void *))(void *)fn, NULL, NULL); }
// Runs those of an image, or all, newest first; one that a handler adds is the newest.
static void cxa_finalize(const void *dso) {
  for (;;) {
    pthread_mutex_lock(&handler_lock);
    Handler **at = &handlers, *h;
    while (dso && *at && (*at)->dso != dso) at = &(*at)->next;
    if ((h = *at)) *at = h->next;
    pthread_mutex_unlock(&handler_lock);
    if (!h) return;
    Handler run = *h;
    free(h);
    run.fn(run.arg);
  }
}
extern int __cxa_thread_atexit_impl(void (*)(void *), void *, void *);
extern void *__dso_handle;
static void run_thread_handlers(void *flag) {
  while (thread_handlers) {
    Handler h = *thread_handlers;
    free(thread_handlers);
    thread_handlers = h.next;
    h.fn(h.arg);
  }
  *(bool *)flag = false;
}
static __thread bool thread_registered;
static void tlv_atexit(void (*fn)(void *), void *arg) {
  // glibc runs its own list before the keys' destructors, one of which frees the objects' memory (macho.c).
  if (!thread_registered) thread_registered = !__cxa_thread_atexit_impl(run_thread_handlers, &thread_registered, &__dso_handle);
  thread_handlers = handler(thread_handlers, fn, arg, NULL);
}
void apx_exit_handlers(void) {
  static _Atomic pthread_t exiting;
  pthread_t none = 0, me = pthread_self();
  if (!atomic_compare_exchange_strong(&exiting, &none, me) && !pthread_equal(none, me)) for (;;) pause();  // another thread is at it
  run_thread_handlers(&thread_registered);
  cxa_finalize(NULL);
}

// ---- dyld's list of images ----
ApxImage *apx_image_by_index(uint32_t i) {
  uint32_t n = (uint32_t)apx_image_count, main = 0;
  if (i >= n) return NULL;
  while (main < n && apx_images[main] != apx_main_image) main++;
  if (main == n || i > main) return apx_images[i];
  return i ? apx_images[i - 1] : apx_main_image;
}
typedef void (*ImageFn)(const void *header, intptr_t slide);
static struct { ImageFn fn; int told; } image_fns[64];
static int nimage_fns;
static pthread_mutex_t image_lock = PTHREAD_RECURSIVE_MUTEX_INITIALIZER_NP;
static void dyld_register_add(ImageFn fn) {
  pthread_mutex_lock(&image_lock);
  int n = apx_image_count;
  if (nimage_fns == 64) apx_gap("_dyld_register_func_for_add_image: more than 64 functions");
  else { image_fns[nimage_fns].fn = fn; image_fns[nimage_fns++].told = n; }
  for (int i = 0; i < n; i++) { ApxImage *img = apx_image_by_index((uint32_t)i); fn(img->text, img->slide); }
  pthread_mutex_unlock(&image_lock);
}
static void dyld_register_remove(ImageFn fn) { (void)fn; }  // nothing is ever unloaded
void apx_images_added(void) {
  pthread_mutex_lock(&image_lock);
  for (int i = 0; i < nimage_fns; i++)
    while (image_fns[i].told < apx_image_count) { ApxImage *img = apx_images[image_fns[i].told++]; image_fns[i].fn(img->text, img->slide); }
  pthread_mutex_unlock(&image_lock);
}

// ---- Locales: Darwin numbers the categories differently, and NULL is the C locale ----
static const struct { int category, mask; } categories[] = {  // in Darwin's order: LC_ALL is 0, and a mask's lowest bit LC_COLLATE
    {LC_ALL, LC_ALL_MASK}, {LC_COLLATE, LC_COLLATE_MASK}, {LC_CTYPE, LC_CTYPE_MASK}, {LC_MONETARY, LC_MONETARY_MASK},
    {LC_NUMERIC, LC_NUMERIC_MASK}, {LC_TIME, LC_TIME_MASK}, {LC_MESSAGES, LC_MESSAGES_MASK}};
static const int mask_order[] = {1, 2, 6, 3, 4, 5};  // index in `categories` of bits 0 to 5
static int mb_cur_max = 1;
// The image has only the C locales: another name with UTF-8 gets C.UTF-8's characters, without that language's formats.
static const char *utf8_instead(const char *name) {
  size_t n = name ? strlen(name) : 0;
  if (n < 5 || (strcasecmp(name + n - 5, "UTF-8") && strcasecmp(name + n - 4, "UTF8"))) return NULL;
  if (n > 5) {
    char what[100];
    snprintf(what, sizeof what, "locale %s (C.UTF-8 is used)", name);
    apx_gap(what);
  }
  return "C.UTF-8";
}
static char *sh_setlocale(int category, const char *name) {
  if (category < 0 || category > 6) return NULL;
  if (name && !*name) name = "C";  // an iOS app has no LANG; the one here is the user's of this machine
  char *r = setlocale(categories[category].category, name);
  if (!r && utf8_instead(name)) r = setlocale(categories[category].category, "C.UTF-8");
  mb_cur_max = (int)MB_CUR_MAX;
  return r;
}
static locale_t c_locale;
static void make_c_locale(void) { c_locale = newlocale(LC_ALL_MASK, "C", NULL); }
static locale_t of(locale_t l) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, make_c_locale);
  return l && l != LC_GLOBAL_LOCALE ? l : c_locale;
}
#define WITH(l, type, call) do { locale_t was_ = uselocale(of(l)); type r_ = call; uselocale(was_); return r_; } while (0)
static locale_t sh_newlocale(int mask, const char *name, locale_t base) {
  int m = 0;
  for (int i = 0; i < 6; i++) if (mask >> i & 1) m |= categories[mask_order[i]].mask;
  if (!name || !*name) name = "C";
  locale_t l = newlocale(m, name, base);
  return l || !utf8_instead(name) ? l : newlocale(m, "C.UTF-8", base);
}
static locale_t sh_duplocale(locale_t l) { return duplocale(l == LC_GLOBAL_LOCALE ? l : of(l)); }
static int sh_freelocale(locale_t l) { if (l && l != LC_GLOBAL_LOCALE && l != c_locale) freelocale(l); return 0; }
static const char *querylocale(int mask, locale_t l) {
  for (int i = 0; i < 6; i++) if (mask >> i & 1) return nl_langinfo_l(NL_LOCALE_NAME(categories[mask_order[i]].category), of(l));
  return NULL;
}
static struct lconv *sh_localeconv(void) {
  static __thread struct lconv c;
  c = *localeconv();
  char space = c.int_p_sep_by_space;  // the two swapped fields are the only difference
  c.int_p_sep_by_space = c.int_n_cs_precedes;
  c.int_n_cs_precedes = space;
  return &c;
}
static struct lconv *localeconv_l(locale_t l) { WITH(l, struct lconv *, sh_localeconv()); }
static char *sh_nl_langinfo(int item) {
  static const int items[] = {CODESET, D_T_FMT, D_FMT, T_FMT, T_FMT_AMPM, AM_STR, PM_STR, DAY_1, DAY_2, DAY_3, DAY_4, DAY_5, DAY_6, DAY_7,
                              ABDAY_1, ABDAY_2, ABDAY_3, ABDAY_4, ABDAY_5, ABDAY_6, ABDAY_7, MON_1, MON_2, MON_3, MON_4, MON_5, MON_6, MON_7,
                              MON_8, MON_9, MON_10, MON_11, MON_12, ABMON_1, ABMON_2, ABMON_3, ABMON_4, ABMON_5, ABMON_6, ABMON_7, ABMON_8,
                              ABMON_9, ABMON_10, ABMON_11, ABMON_12, ERA, ERA_D_FMT, ERA_D_T_FMT, ERA_T_FMT, ALT_DIGITS, RADIXCHAR, THOUSEP,
                              YESEXPR, NOEXPR};
  if (item < 0 || (size_t)item >= sizeof items / sizeof *items) return "";
  char *s = nl_langinfo(items[item]);
  return item || strcmp(s, "ANSI_X3.4-1968") ? s : "US-ASCII";
}
static int mb_cur_max_now(void) { return (int)MB_CUR_MAX; }
static int mb_cur_max_l(locale_t l) { WITH(l, int, (int)MB_CUR_MAX); }

// ---- Characters: ctype.h's masks, which apps test inline ----
extern int apx_ascii_mask(int c, unsigned long mask);
int apx_wide_mask(int c, unsigned long mask) {
  static const struct { unsigned bit; int (*is)(wint_t); } kinds[] = {
      {0x100, iswalpha}, {0x200, iswcntrl}, {0x800, iswgraph}, {0x1000, iswlower}, {0x2000, iswpunct}, {0x4000, iswspace},
      {0x8000, iswupper}, {0x20000, iswblank}, {0x40000, iswprint}};
  int r = 0;
  for (size_t i = 0; i < sizeof kinds / sizeof *kinds; i++) if ((mask & kinds[i].bit) && kinds[i].is((wint_t)c)) r |= (int)kinds[i].bit;
  return r;
}
int apx_wide_lower(int c) { return (int)towlower((wint_t)c); }
int apx_wide_upper(int c) { return (int)towupper((wint_t)c); }
static int maskrune_l(int c, unsigned long mask, locale_t l) {
  if (c >= 0 && c < 128) return apx_ascii_mask(c, mask);
  WITH(l, int, apx_wide_mask(c, mask));
}
static int toupper_l_(int c, locale_t l) { return (int)towupper_l((wint_t)c, of(l)); }
static int tolower_l_(int c, locale_t l) { return (int)towlower_l((wint_t)c, of(l)); }
static unsigned sh_wctype(const char *name) {
  static const struct { const char *name; unsigned mask; } names[] = {
      {"alnum", 0x500}, {"alpha", 0x100}, {"blank", 0x20000}, {"cntrl", 0x200}, {"digit", 0x400}, {"graph", 0x800}, {"lower", 0x1000},
      {"print", 0x40000}, {"punct", 0x2000}, {"space", 0x4000}, {"upper", 0x8000}, {"xdigit", 0x10000}};
  for (size_t i = 0; i < sizeof names / sizeof *names; i++) if (!strcmp(name, names[i].name)) return names[i].mask;
  return 0;
}
static int sh_iswctype(int c, unsigned mask) { return c >= 0 && c < 128 ? apx_ascii_mask(c, mask) : apx_wide_mask(c, mask); }
static int iswctype_l_(int c, unsigned mask, locale_t l) { return maskrune_l(c, mask, l); }

// Darwin's mbstate_t has 128 bytes, zero at first like glibc's, which fits in.
static wint_t btowc_l(int c, locale_t l) { WITH(l, wint_t, btowc(c)); }
static int wctob_l(wint_t c, locale_t l) { WITH(l, int, wctob(c)); }
static int mbtowc_l(wchar_t *out, const char *s, size_t n, locale_t l) { WITH(l, int, mbtowc(out, s, n)); }
static size_t mbrtowc_l(wchar_t *out, const char *s, size_t n, mbstate_t *st, locale_t l) { WITH(l, size_t, mbrtowc(out, s, n, st)); }
static size_t mbrlen_l(const char *s, size_t n, mbstate_t *st, locale_t l) { WITH(l, size_t, mbrlen(s, n, st)); }
static size_t mbsrtowcs_l(wchar_t *out, const char **s, size_t n, mbstate_t *st, locale_t l) { WITH(l, size_t, mbsrtowcs(out, s, n, st)); }
static size_t mbsnrtowcs_l(wchar_t *out, const char **s, size_t in, size_t n, mbstate_t *st, locale_t l) { WITH(l, size_t, mbsnrtowcs(out, s, in, n, st)); }
static size_t wcrtomb_l(char *out, wchar_t c, mbstate_t *st, locale_t l) { WITH(l, size_t, wcrtomb(out, c, st)); }
static size_t wcsnrtombs_l(char *out, const wchar_t **s, size_t in, size_t n, mbstate_t *st, locale_t l) { WITH(l, size_t, wcsnrtombs(out, s, in, n, st)); }

static double sh_strtod_l(const char *s, char **end, locale_t l) { return strtod_l(s, end, of(l)); }
static float sh_strtof_l(const char *s, char **end, locale_t l) { return strtof_l(s, end, of(l)); }
static long long sh_strtoll_l(const char *s, char **end, int base, locale_t l) { return strtoll_l(s, end, base, of(l)); }
static unsigned long long sh_strtoull_l(const char *s, char **end, int base, locale_t l) { return strtoull_l(s, end, base, of(l)); }
static int sh_strcoll_l(const char *a, const char *b, locale_t l) { return strcoll_l(a, b, of(l)); }
static int sh_wcscoll_l(const wchar_t *a, const wchar_t *b, locale_t l) { return wcscoll_l(a, b, of(l)); }
static size_t sh_strxfrm_l(char *out, const char *s, size_t n, locale_t l) { return strxfrm_l(out, s, n, of(l)); }
static size_t sh_wcsxfrm_l(wchar_t *out, const wchar_t *s, size_t n, locale_t l) { return wcsxfrm_l(out, s, n, of(l)); }
static size_t sh_strftime_l(char *out, size_t n, const char *f, const struct tm *t, locale_t l) { return strftime_l(out, n, f, t, of(l)); }

// Variadic functions, reached through msgsend.S with a pointer to the arguments.
extern int sh_snprintf(char *s, size_t cap, const char *fmt, char *ap), sh_asprintf(char **s, const char *fmt, char *ap),
    sh_sscanf(const char *s, const char *fmt, char *ap);
int sh_snprintf_l(char *s, size_t cap, locale_t l, const char *fmt, char *ap) { WITH(l, int, sh_snprintf(s, cap, fmt, ap)); }
int sh_asprintf_l(char **s, locale_t l, const char *fmt, char *ap) { WITH(l, int, sh_asprintf(s, fmt, ap)); }
int sh_sscanf_l(const char *s, locale_t l, const char *fmt, char *ap) { WITH(l, int, sh_sscanf(s, fmt, ap)); }
int sh_swprintf(wchar_t *s, size_t cap, const wchar_t *fmt, char *ap) {
  wchar_t *f = malloc((wcslen(fmt) + 1) * sizeof *f), *o = f;  // without L: a long double is a double
  if (!f) return -1;
  for (const wchar_t *p = fmt; *p;) {
    if ((*o++ = *p++) != '%') continue;
    if (*p == '%') { *o++ = *p++; continue; }
    while (*p && !(*p >= 'a' && *p <= 'z') && !(*p >= 'A' && *p <= 'Z')) *o++ = *p++;
    if (*p == 'L') p++;
  }
  *o = 0;
  va_list va;
  apx_to_va(&va, ap);
  int n = vswprintf(s, cap, f, va);
  free(f);
  return n;
}
extern void apx_va_snprintf_l(), apx_va_asprintf_l(), apx_va_sscanf_l(), apx_va_swprintf();

// ---- Files, for std::filesystem ----
static int at_dir(int dir) { return dir == -2 ? AT_FDCWD : dir; }
static int sh_unlinkat(int dir, const char *p, int flags) { return unlinkat(at_dir(dir), p, flags & 0x80 ? AT_REMOVEDIR : 0); }
static int sh_fchmod(int fd, uint16_t mode) { return fchmod(fd, mode); }
static int sh_fchmodat(int dir, const char *p, uint16_t mode, int flags) { return fchmodat(at_dir(dir), p, mode, flags & 0x20 ? AT_SYMLINK_NOFOLLOW : 0); }
static int sh_utimensat(int dir, const char *p, const struct timespec t[2], int flags) {
  struct timespec to[2];
  for (int i = 0; t && i < 2; i++) {
    to[i] = t[i];
    if (t[i].tv_nsec == -1) to[i].tv_nsec = UTIME_NOW;
    if (t[i].tv_nsec == -2) to[i].tv_nsec = UTIME_OMIT;
  }
  return utimensat(at_dir(dir), p, t ? to : NULL, flags & 0x20 ? AT_SYMLINK_NOFOLLOW : 0);
}
typedef struct { uint64_t bsize, frsize; uint32_t blocks, bfree, bavail, files, ffree, favail; uint64_t fsid, flag, namemax; } DarwinStatvfs;
static int statvfs_out(int r, const struct statvfs *s, DarwinStatvfs *d) {
  if (r) return r;
  uint64_t unit = s->f_frsize;
  while (s->f_blocks > (uint64_t)UINT32_MAX * (unit / s->f_frsize)) unit *= 2;  // its counts have 32 bits
  uint64_t by = unit / s->f_frsize;
#define SMALL(v) (uint32_t)((v) > UINT32_MAX ? UINT32_MAX : (v))
  *d = (DarwinStatvfs){.bsize = s->f_bsize, .frsize = unit, .blocks = SMALL(s->f_blocks / by), .bfree = SMALL(s->f_bfree / by),
                       .bavail = SMALL(s->f_bavail / by), .files = SMALL(s->f_files), .ffree = SMALL(s->f_ffree),
                       .favail = SMALL(s->f_favail), .fsid = s->f_fsid, .namemax = s->f_namemax};
#undef SMALL
  return 0;
}
static int sh_statvfs(const char *p, DarwinStatvfs *d) { struct statvfs s; return statvfs_out(statvfs(p, &s), &s, d); }
static int sh_fstatvfs(int fd, DarwinStatvfs *d) { struct statvfs s; return statvfs_out(fstatvfs(fd, &s), &s, d); }
static long sh_pathconf(const char *p, int name) {  // the first nine names agree, from 1 here and from 0 there
  if (name == 5) return 1024;                       // PATH_MAX
  if (name < 1 || name > 9) { errno = EINVAL; return -1; }
  return pathconf(p, name - 1);
}
static void *copyfile_state_alloc(void) { return calloc(1, 64); }
static int copyfile_state_free(void *s) { free(s); return 0; }
static int fcopyfile(int from, int to, void *state, uint32_t flags) {
  (void)state;
  if (flags & ~8u) apx_gap("fcopyfile: only COPYFILE_DATA is copied");
  char buf[65536];
  ssize_t n;
  while ((n = read(from, buf, sizeof buf)) > 0 || (n < 0 && errno == EINTR))
    for (ssize_t done = 0, w; done < n; done += w)
      if ((w = write(to, buf + done, (size_t)(n - done))) < 0) { if (errno != EINTR) return -1; w = 0; }
  return n < 0 ? -1 : 0;
}

// ---- Threads and atomics ----
static uint32_t pthread_mach_thread_np(pthread_t t) { return pthread_equal(t, pthread_self()) ? (uint32_t)gettid() : (uint32_t)((uintptr_t)t >> 8); }
// UL_COMPARE_AND_WAIT and its 64-bit form: waits while the value is there. The low bits of an error are Darwin's errno.
static int ulock_wait(uint32_t op, void *addr, uint64_t value, uint32_t microseconds) {
  if ((op & 0xff) != 1 && (op & 0xff) != 5) { errno = EINVAL; return -1; }
  if ((op & 0xff) == 5 && atomic_load((_Atomic uint64_t *)addr) != value) return 0;
  struct timespec t = {microseconds / 1000000, (long)(microseconds % 1000000) * 1000};
  if (!syscall(SYS_futex, addr, FUTEX_WAIT_PRIVATE, (uint32_t)value, microseconds ? &t : NULL, NULL, 0) || errno == EAGAIN) { errno = 0; return 0; }
  return -1;
}
static int ulock_wake(uint32_t op, void *addr, uint64_t value) {
  (void)value;
  long n = syscall(SYS_futex, addr, FUTEX_WAKE_PRIVATE, op & 0x100 ? INT_MAX : 1, NULL, NULL, 0);  // ULF_WAKE_ALL
  if (n > 0) return 0;
  errno = ENOENT;
  return -1;
}
extern __int128 __divti3(__int128, __int128), __modti3(__int128, __int128);
extern unsigned __int128 __udivti3(unsigned __int128, unsigned __int128), __umodti3(unsigned __int128, unsigned __int128);

#define AS(name, fn) {name, (void *)fn}
const ApxSym apx_syms_cxx[] = {
    // SYMBOLS-BEGIN
    AS("___cxa_atexit", cxa_atexit), AS("_atexit", sh_atexit), AS("___cxa_finalize", cxa_finalize), AS("__tlv_atexit", tlv_atexit),
    AS("__dyld_register_func_for_add_image", dyld_register_add), AS("__dyld_register_func_for_remove_image", dyld_register_remove),
    // locales
    AS("_setlocale", sh_setlocale), AS("_newlocale", sh_newlocale), AS("_duplocale", sh_duplocale), AS("_freelocale", sh_freelocale),
    X(uselocale) X(querylocale) AS("_localeconv", sh_localeconv), X(localeconv_l) AS("_nl_langinfo", sh_nl_langinfo),
    {"___mb_cur_max", &mb_cur_max}, AS("____mb_cur_max", mb_cur_max_now), AS("____mb_cur_max_l", mb_cur_max_l),
    AS("_strtod_l", sh_strtod_l), AS("_strtold_l", sh_strtod_l), AS("_strtof_l", sh_strtof_l), AS("_strtoll_l", sh_strtoll_l),
    AS("_strtoull_l", sh_strtoull_l), AS("_strcoll_l", sh_strcoll_l), AS("_wcscoll_l", sh_wcscoll_l), AS("_strxfrm_l", sh_strxfrm_l),
    AS("_wcsxfrm_l", sh_wcsxfrm_l), AS("_strftime_l", sh_strftime_l), AS("_snprintf_l", apx_va_snprintf_l),
    AS("_asprintf_l", apx_va_asprintf_l), AS("_sscanf_l", apx_va_sscanf_l), X(catopen) X(catgets) X(catclose)
    // characters
    AS("___maskrune_l", maskrune_l), AS("___toupper_l", toupper_l_), AS("___tolower_l", tolower_l_), AS("_wctype", sh_wctype),
    AS("_iswctype", sh_iswctype), AS("_iswctype_l", iswctype_l_), X(iswalnum) X(iswalpha) X(iswblank) X(iswcntrl) X(iswdigit) X(iswgraph)
    X(iswlower) X(iswprint) X(iswpunct) X(iswspace) X(iswupper) X(iswxdigit) X(towlower) X(towupper) X(wctrans) X(towctrans)
    X(btowc) X(wctob) X(mbtowc) X(wctomb) X(mblen) X(mbstowcs) X(wcstombs) X(mbrtowc) X(mbrlen) X(wcrtomb) X(mbsrtowcs) X(mbsnrtowcs)
    X(wcsrtombs) X(wcsnrtombs) X(mbsinit) X(btowc_l) X(wctob_l) X(mbtowc_l) X(mbrtowc_l) X(mbrlen_l) X(mbsrtowcs_l) X(mbsnrtowcs_l)
    X(wcrtomb_l) X(wcsnrtombs_l)
    X(wcslen) X(wcsnlen) X(wcscpy) X(wcsncpy) X(wcscat) X(wcsncat) X(wcscmp) X(wcsncmp) X(wcscasecmp) X(wcscoll) X(wcsxfrm) X(wcschr)
    X(wcsrchr) X(wcsspn) X(wcscspn) X(wcspbrk) X(wcsstr) X(wcstok) X(wcsdup) X(wmemchr) X(wmemcmp) X(wmemcpy) X(wmemmove) X(wmemset)
    X(wcstol) X(wcstoul) X(wcstoll) X(wcstoull) X(wcstod) X(wcstof) AS("_wcstold", wcstod), X(wcsftime) AS("_swprintf", apx_va_swprintf),
    AS("_vswprintf", sh_swprintf), X(fgetwc) X(fputwc) X(getwc) X(putwc) X(ungetwc) X(fgetws) X(fputws) X(fwide)
    // files, threads, arithmetic
    AS("_unlinkat", sh_unlinkat), AS("_fchmod", sh_fchmod), AS("_fchmodat", sh_fchmodat), AS("_utimensat", sh_utimensat),
    AS("_statvfs", sh_statvfs), AS("_fstatvfs", sh_fstatvfs), AS("_pathconf", sh_pathconf), X(copyfile_state_alloc) X(copyfile_state_free)
    X(fcopyfile) X(pthread_mach_thread_np) AS("___ulock_wait", ulock_wait), AS("___ulock_wake", ulock_wake),
    X(__divti3) X(__modti3) X(__udivti3) X(__umodti3)
    // SYMBOLS-END
    {NULL, NULL}};
