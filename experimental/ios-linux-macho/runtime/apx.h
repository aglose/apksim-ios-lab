// Services the ELF host gives the Mach-O frameworks (frameworks/), and the few entry points the host calls back.
// Included by both sides. Rules for anything that crosses this boundary:
//   - no variadic functions: Darwin arm64 passes variadic arguments on the stack, Linux in registers;
//   - no bool/char/short return values: Darwin callers expect them extended to 32 bits, so return int;
//   - callbacks into Mach-O code take int for BOOL, for the same reason.
#ifndef APX_H
#define APX_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

// ---- Log and gaps ----
void apx_log(const char *line);  // one line to stderr, prefixed
// Something an app used that is not implemented. Logged once per name and listed by the `gaps` control command, which
// the app tests assert on: call it rather than silently doing nothing.
void apx_gap(const char *what);
// "Image`symbol + offset" of a code address, for call stacks.
void apx_symbolize(const void *pc, char *out, size_t cap);

// ---- Launch parameters ----
// Keys: bundlePath, bundleId, execName, dataDir (the app container: Documents, Library, tmp), locale, timezone,
// appearance (dark|light), proxy (host:port), caCert (PEM path), fontsDir. NULL when not set.
const char *apx_param(const char *key);
void apx_set_param(const char *key, const char *value);

// ---- Clock, main run loop ----
double apx_now(void);  // monotonic seconds
int apx_is_main_thread(void);
typedef void (*apx_fn)(void *ctx);
void apx_main_async(apx_fn fn, void *ctx);  // any thread; same FIFO as dispatch_async(dispatch_get_main_queue())
// Main-loop timer. fire_at is on apx_now()'s clock; interval 0 fires once. Runs on the main thread.
typedef struct ApxTimer ApxTimer;
ApxTimer *apx_timer_start(double fire_at, double interval, apx_fn fn, void *ctx);
void apx_timer_stop(ApxTimer *t);  // main thread; safe inside its own callback
// Runs main-loop work until apx_now() >= until (or, with once != 0, until one source was handled). Re-entrant.
// Returns the number of sources handled.
int apx_run_loop(double until, int once);
void apx_run_loop_wake(void);
// Ends the outermost apx_run_loop_forever and the process.
void apx_run_loop_forever(void);
void apx_exit(int code, const char *why);

// ---- UIKit's side, called by the host on the main thread ----
typedef struct {
  // One control command this runner does not handle itself (runtime/main.c). Returns a malloc'd reply (may contain
  // newlines; the server folds them), or NULL when the command is unknown.
  char *(*command)(const char *raw, int argc, char **argv);
  // Lays out and draws the windows into premultiplied BGRA (cairo ARGB32), device pixels.
  void (*render)(uint8_t *pixels, int width, int height, int stride);
  int (*needs_render)(void);  // 1: something changed since the last render; 2: only an endless animation (a spinner) moved
  int (*busy)(void);          // an animation, a gesture or a transition is running (for `settle`)
  void (*screen_size)(int *width, int *height, double *scale);  // current device pixels, after rotation
} ApxUI;
void apx_ui_register(const ApxUI *ui);

// ---- Text (runtime/gfx.c): FreeType shapes and metrics, drawn into a cairo context ----
typedef struct ApxFont ApxFont;  // immortal, cached by its key
// weight 100..900 (400 regular, 700 bold). family NULL = the system font (Inter), "monospace" = the mono system font.
ApxFont *apx_font(const char *family, int weight, int italic);
// out: ascent, descent (positive), leading, capHeight, xHeight, for the size in points.
void apx_font_metrics(ApxFont *font, double size, double out[5]);
// Width of UTF-16 text on one line; advances (n entries, 0 for the 2nd half of a pair and for combining marks) optional.
double apx_text_width(ApxFont *font, double size, const uint16_t *text, size_t n, double *advances);
// Draws with cr's current source; (x, baseline) in user space.
void apx_text_draw(void *cr, ApxFont *font, double size, const uint16_t *text, size_t n, double x, double baseline);

// ---- Images (runtime/gfx.c) ----
// PNG/JPEG bytes to a new cairo ARGB32 image surface, or NULL.
void *apx_image_decode(const uint8_t *bytes, size_t len);
// Malloc'd PNG/JPEG bytes of a cairo ARGB32 surface; *len set. quality 1..100.
uint8_t *apx_image_encode_png(void *surface, size_t *len);
uint8_t *apx_image_encode_jpeg(void *surface, int quality, size_t *len);

// ---- HTTP(S) (runtime/net.c, libcurl) ----
typedef struct {
  const char *method, *url;
  const char *const *headers;  // "Name: value", NULL-terminated
  const uint8_t *body;
  size_t body_len;
  double timeout;  // seconds, 0 = 60
  int follow_redirects;
} ApxHttpRequest;
typedef struct {
  int status;           // 0 when no response arrived
  int error;            // 0, or an NSURLError code (-1001 timed out, -1003 no host, -1004 refused, -1009 offline...)
  char *error_text;
  char *final_url;
  char *headers;        // last response's header lines, "\n"-separated
  uint8_t *body;
  size_t body_len;
} ApxHttpResponse;
// Blocking: call from a worker thread. *cancel (may be NULL) polled during the transfer. Free with apx_http_free.
ApxHttpResponse *apx_http(const ApxHttpRequest *req, volatile int *cancel);
void apx_http_free(ApxHttpResponse *r);

// ---- Runtime extras (runtime/objc.c), beyond <objc/runtime.h> ----
// Extra bytes after the ivars of an instance made with class_createInstance(cls, extra).
void *apx_extra_bytes(void *obj);
// Marks a class whose instances are constant data in an image and must never be retained, released or freed.
void apx_class_set_immortal(void *cls);

#ifdef __cplusplus
}
#endif
#endif
