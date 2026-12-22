// In-process UIWindow/CALayer BGRA framebuffer capture for UIKitForMac apps.
// Renders visible UIWindow presentation layers into a reusable BGRA CGBitmapContext
// on the main thread and hands pixels directly to native/ios/common/ios_protocol + ios_encoder.
#import "shim_capture.h"
#import "shim_tree.h"

#include "../common/ios_encoder.h"

#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <os/lock.h>
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

@interface ApksimCaptureDriver : NSObject
@property (nonatomic, strong, nullable) CADisplayLink *displayLink;
- (void)onDisplayLink:(CADisplayLink *)link;
@end

static os_unfair_lock gServerLock = OS_UNFAIR_LOCK_INIT;
static ApksimServer *gServer = NULL;
static ApksimCaptureDriver *gDriver = nil;

// Reusable BGRA capture buffer (accessed on main thread only).
static uint8_t *gPixelBuf = NULL;
static size_t gPixelCap = 0;
static CGColorSpaceRef gColorSpace = NULL;

// Shared atomic/locked telemetry read from control/settle threads.
static _Atomic uint64_t gFrameCount = 0;
static _Atomic uint64_t gLastPixelHash = 0;
static _Atomic int64_t gLastChangeNanos = 0;
static _Atomic int64_t gLastCaptureNanos = 0;
static _Atomic int gMaxFps = 60;
static _Atomic int gStreamingActive = 0;
static _Atomic int gRedrawPending = 0;
static _Atomic int gShutdown = 0;

static os_unfair_lock gDimLock = OS_UNFAIR_LOCK_INIT;
static int gLastWidth = 0;
static int gLastHeight = 0;
static double gLastScale = 2.0;

static void run_capture_main_sync(dispatch_block_t block) {
  if ([NSThread isMainThread]) {
    block();
  } else {
    dispatch_sync(dispatch_get_main_queue(), block);
  }
}

// Fast 64-bit FNV-1a hash of the captured BGRA pixels (samples every 16 bytes for <0.1ms cost
// while still catching single-line text and cursor changes).
static uint64_t hash_pixels(const uint8_t *buf, size_t len) {
  uint64_t h = 14695981039346656037ULL;
  // Combine exact byte length so size changes always differ.
  h ^= (uint64_t)len;
  h *= 1099511628211ULL;
  size_t i = 0;
  for (; i + 8 <= len; i += 16) {
    uint64_t word = 0;
    memcpy(&word, buf + i, 8);
    h ^= word;
    h *= 1099511628211ULL;
  }
  for (; i < len; i++) {
    h ^= buf[i];
    h *= 1099511628211ULL;
  }
  return h;
}

// Renders all visible UIWindows into gPixelBuf as 32-bit premultiplied BGRA.
// Must run on the main thread. Returns YES when a valid frame was rendered.
static BOOL render_windows_on_main(int *wOut, int *hOut, double *scaleOut, BOOL *changedOut) {
  NSArray<UIWindow *> *windows = apksim_shim_all_windows(YES);
  if (windows.count == 0) return NO;

  UIWindow *primary = apksim_shim_key_window() ?: windows.firstObject;
  if (!primary) return NO;

  CGFloat scale = apksim_shim_display_scale(primary);
  CGRect primaryBounds = primary.bounds;
  int w = (int)llround(primaryBounds.size.width * scale);
  int h = (int)llround(primaryBounds.size.height * scale);
  if (w < 2 || h < 2) return NO;
  if (w > 8192) w = 8192;
  if (h > 8192) h = 8192;

  size_t needed = (size_t)w * (size_t)h * 4;
  if (!gPixelBuf || gPixelCap < needed) {
    uint8_t *grown = realloc(gPixelBuf, needed);
    if (!grown) return NO;
    gPixelBuf = grown;
    gPixelCap = needed;
  }
  memset(gPixelBuf, 0, needed);

  if (!gColorSpace) {
    gColorSpace = CGColorSpaceCreateDeviceRGB();
  }
  if (!gColorSpace) return NO;

  // PremultipliedFirst + ByteOrder32Little lays out bytes as B, G, R, A in memory,
  // matching kCVPixelFormatType_32BGRA and FrameStream's BGRA pixel order.
  CGBitmapInfo bitmapInfo = (CGBitmapInfo)kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst;
  CGContextRef ctx = CGBitmapContextCreate(gPixelBuf, (size_t)w, (size_t)h, 8, (size_t)w * 4, gColorSpace, bitmapInfo);
  if (!ctx) return NO;

  // Flip CoreGraphics bottom-left origin to UIKit top-left origin and scale points -> pixels.
  CGContextTranslateCTM(ctx, 0.0, (CGFloat)h);
  CGContextScaleCTM(ctx, scale, -scale);

  // Fill opaque background (matches dark/light interface style) before compositing windows.
  BOOL isDark = (primary.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
  if (isDark) {
    CGContextSetRGBFillColor(ctx, 0.0, 0.0, 0.0, 1.0);
  } else {
    CGContextSetRGBFillColor(ctx, 1.0, 1.0, 1.0, 1.0);
  }
  CGContextFillRect(ctx, CGRectMake(0.0, 0.0, primaryBounds.size.width, primaryBounds.size.height));

  for (UIWindow *win in windows) {
    CGContextSaveGState(ctx);
    CGPoint origin = win.frame.origin;
    if (origin.x != 0.0 || origin.y != 0.0) {
      CGContextTranslateCTM(ctx, origin.x - primary.frame.origin.x, origin.y - primary.frame.origin.y);
    }
    CALayer *layer = win.layer.presentationLayer ?: win.layer;
    [layer renderInContext:ctx];
    CGContextRestoreGState(ctx);
  }
  CGContextRelease(ctx);

  os_unfair_lock_lock(&gDimLock);
  gLastWidth = w;
  gLastHeight = h;
  gLastScale = (double)scale;
  os_unfair_lock_unlock(&gDimLock);

  uint64_t hVal = hash_pixels(gPixelBuf, needed);
  uint64_t prevHash = atomic_exchange(&gLastPixelHash, hVal);
  BOOL changed = (hVal != prevHash);
  int64_t now = apksim_mono_nanos();
  if (changed) {
    atomic_store(&gLastChangeNanos, now);
  }
  atomic_store(&gLastCaptureNanos, now);
  atomic_fetch_add(&gFrameCount, 1);

  if (wOut) *wOut = w;
  if (hOut) *hOut = h;
  if (scaleOut) *scaleOut = (double)scale;
  if (changedOut) *changedOut = changed;
  return YES;
}

static void capture_and_push_on_main(BOOL forceRedraw) {
  if (atomic_load(&gShutdown)) return;
  int w = 0, h = 0;
  if (!render_windows_on_main(&w, &h, NULL, NULL)) return;
  os_unfair_lock_lock(&gServerLock);
  if (gServer && !atomic_load(&gShutdown)) {
    apksim_server_push_frame(gServer, gPixelBuf, w, h, w * 4, true);
    if (forceRedraw) {
      apksim_server_force_redraw(gServer);
    }
  }
  os_unfair_lock_unlock(&gServerLock);
}

@implementation ApksimCaptureDriver

- (void)onDisplayLink:(CADisplayLink *)link {
  (void)link;
  if (atomic_load(&gShutdown)) return;
  BOOL forced = atomic_exchange(&gRedrawPending, 0) != 0;
  if (!forced && !atomic_load(&gStreamingActive)) return;

  int maxFps = atomic_load(&gMaxFps);
  if (maxFps < 1) maxFps = 1;
  if (maxFps > 120) maxFps = 120;

  if (!forced) {
    int64_t minIntervalNs = 1000000000LL / (int64_t)maxFps;
    int64_t now = apksim_mono_nanos();
    int64_t last = atomic_load(&gLastCaptureNanos);
    if (last > 0 && (now - last) < (minIntervalNs - 1000000LL)) {
      return;
    }
  }
  capture_and_push_on_main(forced);
}

@end

static void ensure_display_link_on_main(BOOL shouldRun) {
  if (atomic_load(&gShutdown)) return;
  if (!gDriver) {
    gDriver = [[ApksimCaptureDriver alloc] init];
  }
  if (shouldRun) {
    if (!gDriver.displayLink) {
      CADisplayLink *link = [CADisplayLink displayLinkWithTarget:gDriver selector:@selector(onDisplayLink:)];
      int fps = atomic_load(&gMaxFps);
      if (fps < 1) fps = 1;
      if (fps > 120) fps = 120;
      if (@available(iOS 15.0, macCatalyst 15.0, *)) {
        link.preferredFrameRateRange = CAFrameRateRangeMake((float)fps, (float)fps, (float)fps);
      }
      [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
      gDriver.displayLink = link;
    }
    gDriver.displayLink.paused = NO;
  } else {
    if (gDriver.displayLink) {
      gDriver.displayLink.paused = YES;
    }
  }
}

void apksim_shim_capture_init(ApksimServer *server, int maxFps) {
  atomic_store(&gShutdown, 0);
  os_unfair_lock_lock(&gServerLock);
  gServer = server;
  os_unfair_lock_unlock(&gServerLock);
  if (maxFps >= 1 && maxFps <= 120) {
    atomic_store(&gMaxFps, maxFps);
  }
  atomic_store(&gLastChangeNanos, apksim_mono_nanos());
}

void apksim_shim_capture_set_streaming(BOOL active) {
  atomic_store(&gStreamingActive, active ? 1 : 0);
  dispatch_async(dispatch_get_main_queue(), ^{
    ensure_display_link_on_main(active);
    if (active) {
      capture_and_push_on_main(YES);
    }
  });
}

void apksim_shim_capture_request_redraw(void) {
  atomic_store(&gRedrawPending, 1);
  dispatch_async(dispatch_get_main_queue(), ^{
    NSArray<UIWindow *> *wins = apksim_shim_all_windows(YES);
    for (UIWindow *w in wins) {
      [w setNeedsDisplay];
      [w setNeedsLayout];
    }
    capture_and_push_on_main(YES);
    atomic_store(&gRedrawPending, 0);
  });
}

void apksim_shim_capture_set_max_fps(int maxFps) {
  if (maxFps < 1) maxFps = 1;
  if (maxFps > 120) maxFps = 120;
  atomic_store(&gMaxFps, maxFps);
  dispatch_async(dispatch_get_main_queue(), ^{
    if (gDriver.displayLink) {
      if (@available(iOS 15.0, macCatalyst 15.0, *)) {
        gDriver.displayLink.preferredFrameRateRange =
            CAFrameRateRangeMake((float)maxFps, (float)maxFps, (float)maxFps);
      }
    }
  });
}

int apksim_shim_capture_get_max_fps(void) {
  return atomic_load(&gMaxFps);
}

BOOL apksim_shim_capture_shot(NSString *path, NSError **errorOut) {
  if (path.length == 0) {
    if (errorOut) {
      *errorOut = [NSError errorWithDomain:@"dev.apksim.ios.uikitmac.capture"
                                      code:1
                                  userInfo:@{NSLocalizedDescriptionKey: @"empty screenshot path"}];
    }
    return NO;
  }

  __block uint8_t *copyBuf = NULL;
  __block int w = 0;
  __block int h = 0;
  __block BOOL captured = NO;

  run_capture_main_sync(^{
    if (!render_windows_on_main(&w, &h, NULL, NULL)) return;
    size_t n = (size_t)w * (size_t)h * 4;
    copyBuf = malloc(n);
    if (!copyBuf) return;
    memcpy(copyBuf, gPixelBuf, n);
    captured = YES;
  });

  if (!captured || !copyBuf) {
    free(copyBuf);
    if (errorOut) {
      *errorOut = [NSError errorWithDomain:@"dev.apksim.ios.uikitmac.capture"
                                      code:2
                                  userInfo:@{NSLocalizedDescriptionKey: @"no visible UIWindow to capture"}];
    }
    return NO;
  }

  // Encode and write PNG off the main thread so UI stays responsive.
  const char *cpath = [path fileSystemRepresentation];
  bool ok = apksim_write_png_file(cpath, copyBuf, w, h, w * 4, true, true);
  free(copyBuf);
  if (!ok && errorOut) {
    *errorOut = [NSError errorWithDomain:@"dev.apksim.ios.uikitmac.capture"
                                    code:3
                                userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"failed to write PNG to %@", path]}];
  }
  return ok ? YES : NO;
}

BOOL apksim_shim_capture_sample_changed(void) {
  __block BOOL changed = NO;
  run_capture_main_sync(^{
    (void)render_windows_on_main(NULL, NULL, NULL, &changed);
  });
  return changed;
}

void apksim_shim_capture_dimensions(int *widthOut, int *heightOut, double *scaleOut) {
  os_unfair_lock_lock(&gDimLock);
  int w = gLastWidth;
  int h = gLastHeight;
  double s = gLastScale;
  os_unfair_lock_unlock(&gDimLock);

  if (w == 0 || h == 0) {
    run_capture_main_sync(^{
      UIWindow *win = apksim_shim_key_window();
      if (win) {
        CGFloat sc = apksim_shim_display_scale(win);
        os_unfair_lock_lock(&gDimLock);
        gLastWidth = (int)llround(win.bounds.size.width * sc);
        gLastHeight = (int)llround(win.bounds.size.height * sc);
        gLastScale = (double)sc;
        os_unfair_lock_unlock(&gDimLock);
      }
    });
    os_unfair_lock_lock(&gDimLock);
    w = gLastWidth;
    h = gLastHeight;
    s = gLastScale;
    os_unfair_lock_unlock(&gDimLock);
  }

  if (widthOut) *widthOut = w;
  if (heightOut) *heightOut = h;
  if (scaleOut) *scaleOut = s;
}

uint64_t apksim_shim_capture_frame_count(void) {
  return atomic_load(&gFrameCount);
}

int64_t apksim_shim_capture_last_change_nanos(void) {
  return atomic_load(&gLastChangeNanos);
}

static void release_capture_resources_on_main(void) {
  if (gDriver.displayLink) {
    [gDriver.displayLink invalidate];
    gDriver.displayLink = nil;
  }
  free(gPixelBuf);
  gPixelBuf = NULL;
  gPixelCap = 0;
  if (gColorSpace) {
    CGColorSpaceRelease(gColorSpace);
    gColorSpace = NULL;
  }
}

void apksim_shim_capture_shutdown(void) {
  atomic_store(&gStreamingActive, 0);
  atomic_store(&gShutdown, 1);

  // Detach gServer under gServerLock first so any in-flight CADisplayLink push completes
  // before the caller destroys the ApksimServer, and no subsequent tick can touch it.
  os_unfair_lock_lock(&gServerLock);
  gServer = NULL;
  os_unfair_lock_unlock(&gServerLock);

  // Avoid unbounded dispatch_sync to main queue: during early quit, --timeout, or atexit
  // before UIApplicationMain runs, the main queue may not be pumping.
  if ([NSThread isMainThread]) {
    release_capture_resources_on_main();
  } else {
    dispatch_semaphore_t sem = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_main_queue(), ^{
      release_capture_resources_on_main();
      dispatch_semaphore_signal(sem);
    });
    (void)dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(200 * NSEC_PER_MSEC)));
  }
}
