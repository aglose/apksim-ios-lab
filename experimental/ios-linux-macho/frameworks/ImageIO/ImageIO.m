#import <ImageIO/ImageIO.h>
#import "CoreGraphics/CGPrivate.h"
#import "Gif.h"
#import "ImageIO_Private.h"
#include "apx.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define KEY(name, value) const CFStringRef name = CFSTR(value)
KEY(kCGImageSourceTypeIdentifierHint, "kCGImageSourceTypeIdentifierHint");
KEY(kCGImageSourceShouldCache, "kCGImageSourceShouldCache");
KEY(kCGImageSourceShouldCacheImmediately, "kCGImageSourceShouldCacheImmediately");
KEY(kCGImageSourceDecodeRequest, "kCGImageSourceDecodeRequest");
KEY(kCGImageSourceDecodeToSDR, "kCGImageSourceDecodeToSDR");
KEY(kCGImageSourceDecodeToHDR, "kCGImageSourceDecodeToHDR");
KEY(kCGImageSourceShouldAllowFloat, "kCGImageSourceShouldAllowFloat");
KEY(kCGImageSourceCreateThumbnailFromImageIfAbsent, "kCGImageSourceCreateThumbnailFromImageIfAbsent");
KEY(kCGImageSourceCreateThumbnailFromImageAlways, "kCGImageSourceCreateThumbnailFromImageAlways");
KEY(kCGImageSourceThumbnailMaxPixelSize, "kCGImageSourceThumbnailMaxPixelSize");
KEY(kCGImageSourceCreateThumbnailWithTransform, "kCGImageSourceCreateThumbnailWithTransform");
KEY(kCGImageSourceSubsampleFactor, "kCGImageSourceSubsampleFactor");
KEY(kCGImageDestinationLossyCompressionQuality, "kCGImageDestinationLossyCompressionQuality");
KEY(kCGImageDestinationBackgroundColor, "kCGImageDestinationBackgroundColor");
KEY(kCGImageDestinationEmbedThumbnail, "kCGImageDestinationEmbedThumbnail");
KEY(kCGImageDestinationImageMaxPixelSize, "kCGImageDestinationImageMaxPixelSize");
KEY(kCGImagePropertyFileSize, "FileSize");
KEY(kCGImagePropertyPixelWidth, "PixelWidth");
KEY(kCGImagePropertyPixelHeight, "PixelHeight");
KEY(kCGImagePropertyDPIWidth, "DPIWidth");
KEY(kCGImagePropertyDPIHeight, "DPIHeight");
KEY(kCGImagePropertyDepth, "Depth");
KEY(kCGImagePropertyOrientation, "Orientation");
KEY(kCGImagePropertyHasAlpha, "HasAlpha");
KEY(kCGImagePropertyColorModel, "ColorModel");
KEY(kCGImagePropertyColorModelRGB, "RGB");
KEY(kCGImagePropertyColorModelGray, "Gray");
KEY(kCGImagePropertyProfileName, "ProfileName");
KEY(kCGImagePropertyExifDictionary, "{Exif}");
KEY(kCGImagePropertyTIFFDictionary, "{TIFF}");
KEY(kCGImagePropertyGPSDictionary, "{GPS}");
KEY(kCGImagePropertyJFIFDictionary, "{JFIF}");
KEY(kCGImagePropertyJFIFIsProgressive, "IsProgressive");
KEY(kCGImagePropertyPNGDictionary, "{PNG}");
KEY(kCGImagePropertyPNGInterlaceType, "InterlaceType");
KEY(kCGImagePropertyGIFDictionary, "{GIF}");
KEY(kCGImagePropertyGIFLoopCount, "LoopCount");
KEY(kCGImagePropertyGIFDelayTime, "DelayTime");
KEY(kCGImagePropertyGIFUnclampedDelayTime, "UnclampedDelayTime");
KEY(kCGImagePropertyGIFHasGlobalColorMap, "HasGlobalColorMap");
KEY(kCGImagePropertyAPNGLoopCount, "LoopCount");
KEY(kCGImagePropertyAPNGDelayTime, "DelayTime");
KEY(kCGImagePropertyAPNGUnclampedDelayTime, "UnclampedDelayTime");
KEY(kCGImagePropertyHEICSLoopCount, "LoopCount");
KEY(kCGImagePropertyHEICSDelayTime, "DelayTime");
KEY(kCGImagePropertyHEICSUnclampedDelayTime, "UnclampedDelayTime");
KEY(kCGImagePropertyWebPLoopCount, "LoopCount");
KEY(kCGImagePropertyWebPDelayTime, "DelayTime");
KEY(kCGImagePropertyWebPUnclampedDelayTime, "UnclampedDelayTime");
KEY(kCGImagePropertyHEICSDictionary, "{HEICS}");
KEY(kCGImagePropertyWebPDictionary, "{WebP}");
KEY(kCGImagePropertyTIFFOrientation, "Orientation");

typedef enum { UNKNOWN, PNG, JPEG, GIF } Kind;
static Kind kind_of(NSData *d) {
  const uint8_t *b = d.bytes;
  NSUInteger n = d.length;
  if (n > 8 && !memcmp(b, "\x89PNG", 4)) return PNG;
  if (n > 4 && b[0] == 0xFF && b[1] == 0xD8) return JPEG;
  if (n > 12 && !memcmp(b, "GIF8", 4)) return GIF;
  if (n > 12 && !memcmp(b, "RIFF", 4) && !memcmp(b + 8, "WEBP", 4)) apx_gap("ImageIO: WebP");
  if (n > 12 && !memcmp(b + 4, "ftyphei", 7)) apx_gap("ImageIO: HEIC");
  if (n > 4 && !memcmp(b, "%PDF", 4)) apx_gap("ImageIO: PDF images");
  return UNKNOWN;
}

// EXIF's orientation, 1...8, from a JPEG's APP1 segment.
static int jpeg_orientation(const uint8_t *b, size_t n) {
  for (size_t p = 2; p + 4 <= n && b[p] == 0xFF;) {
    if (b[p + 1] == 0xDA) break;
    size_t len = b[p + 2] << 8 | b[p + 3], end = p + 2 + len;
    if (len < 2 || end > n) break;
    if (b[p + 1] == 0xE1 && len >= 16 && !memcmp(b + p + 4, "Exif\0\0", 6)) {
      const uint8_t *t = b + p + 10;
      size_t size = end - (p + 10);
      bool big = t[0] == 'M';
#define U16(o) (big ? t[o] << 8 | t[(o) + 1] : t[o] | t[(o) + 1] << 8)
#define U32(o) (big ? (uint32_t)U16(o) << 16 | (uint32_t)U16((o) + 2) : (uint32_t)U16(o) | (uint32_t)U16((o) + 2) << 16)
      if (size < 14) return 1;
      size_t at = U32(4);
      if (at > size - 2) return 1;
      int entries = U16(at);
      for (at += 2; entries-- > 0 && at + 12 <= size; at += 12)
        if (U16(at) == 0x112) {
          int v = U16(at + 8);
          return v >= 1 && v <= 8 ? v : 1;
        }
      return 1;
    }
    p = end;
  }
  return 1;
}

// The size from the first bytes of a file, for one that is still being loaded, and whether it comes in several passes.
static bool size_of(NSData *data, Kind kind, int *w, int *h, bool *by_and_by) {
  const uint8_t *b = data.bytes;
  size_t n = data.length;
#define BE16(p) (b[p] << 8 | b[(p) + 1])
  if (kind == PNG && n >= 24 && !memcmp(b + 12, "IHDR", 4)) {
    *w = BE16(16) << 16 | BE16(18), *h = BE16(20) << 16 | BE16(22);
    *by_and_by = n > 28 && b[28];  // Adam7
    return true;
  }
  for (size_t p = 2; kind == JPEG && p + 9 <= n && b[p] == 0xFF; p += 2 + (size_t)BE16(p + 2)) {
    int m = b[p + 1];
    if (m < 0xC0 || m > 0xCF || m == 0xC4 || m == 0xC8 || m == 0xCC) continue;
    *h = BE16(p + 5), *w = BE16(p + 7);
    *by_and_by = m == 0xC2;
    return true;
  }
  if (kind == GIF && n >= 10) *w = b[6] | b[7] << 8, *h = b[8] | b[9] << 8;
  return kind == GIF && n >= 10;
}

static CGImageRef from_pixels(uint32_t *pixels, int w, int h) CF_RETURNS_RETAINED {
  cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
  uint8_t *to = cairo_image_surface_get_data(s);
  if (!to) return NULL;
  int stride = cairo_image_surface_get_stride(s);
  for (int y = 0; y < h; y++) memcpy(to + (size_t)y * stride, pixels + (size_t)y * w, (size_t)w * 4);
  cairo_surface_mark_dirty(s);
  CGImageRef image = ApxCGImageCreateWithSurface(s);
  cairo_surface_destroy(s);
  return image;
}

static CGImageRef decode(NSData *data, Kind kind) CF_RETURNS_RETAINED {
  CGDataProviderRef p = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
  CGImageRef image = kind == PNG    ? CGImageCreateWithPNGDataProvider(p, NULL, true, kCGRenderingIntentDefault)
                     : kind == JPEG ? CGImageCreateWithJPEGDataProvider(p, NULL, true, kCGRenderingIntentDefault)
                                    : NULL;
  CGDataProviderRelease(p);
  if (image || kind != PNG) return image;
  ApxGif *g = ApxPngDecode(data.bytes, data.length, 1);  // a file that is cut off: the host's decoder gives nothing
  if (g) image = from_pixels(g->frames[0].pixels, g->width, g->height);
  ApxGifFree(g);
  return image;
}

CGImageRef ApxImageDecode(NSData *data, int *orientation) {
  Kind kind = kind_of(data);
  if (orientation) *orientation = kind == JPEG ? jpeg_orientation(data.bytes, data.length) : 1;
  if (kind != GIF) return kind ? decode(data, kind) : NULL;
  ApxGif *g = ApxGifDecode(data.bytes, data.length, 1);
  CGImageRef image = g ? from_pixels(g->frames[0].pixels, g->width, g->height) : NULL;
  ApxGifFree(g);
  return image;
}

NSData *ApxImageEncode(CGImageRef image, BOOL jpeg, CGFloat quality, int orientation) {
  cairo_surface_t *s = ApxCGImageGetSurface(image);
  if (!s) return nil;
  size_t n = 0;
  int q = (int)lround(quality * 100);
  uint8_t *bytes = jpeg ? apx_image_encode_jpeg(s, q < 1 ? 1 : q > 100 ? 100 : q, &n) : apx_image_encode_png(s, &n);
  if (!bytes) return nil;
  if (!jpeg || orientation <= 1 || orientation > 8 || n < 2)
    return [NSData dataWithBytesNoCopy:bytes length:n freeWhenDone:YES];
  uint8_t exif[] = {0xFF, 0xE1, 0, 34, 'E', 'x', 'i', 'f', 0, 0, 'M', 'M', 0, 42, 0, 0, 0, 8, 0, 1,
                    1, 0x12, 0, 3, 0, 0, 0, 1, 0, (uint8_t)orientation, 0, 0, 0, 0, 0, 0};
  NSMutableData *out = [NSMutableData dataWithCapacity:n + sizeof exif];
  [out appendBytes:bytes length:2];
  [out appendBytes:exif length:sizeof exif];
  [out appendBytes:bytes + 2 length:n - 2];
  free(bytes);
  return out;
}

// ---- CGImageSource ----

@interface ApxCGImageSource : NSObject {
 @public
  NSData *data;
  Kind kind;
  BOOL incomplete;
  ApxGif *gif;  // or an animated PNG
  NSMutableDictionary<NSNumber *, id> *images;
}
@end
@implementation ApxCGImageSource
- (void)dealloc { ApxGifFree(gif); }
- (CFTypeID)_cfTypeID { return CGImageSourceGetTypeID(); }
- (void)load:(NSData *)d {
  @synchronized(self) {
    data = [d copy];
    kind = kind_of(data);
    images = [NSMutableDictionary dictionary];
    ApxGifFree(gif);
    gif = kind == GIF ? ApxGifDecode(data.bytes, data.length, 10000)
          : kind == PNG && ApxPngIsAnimated(data.bytes, data.length) ? ApxPngDecode(data.bytes, data.length, 10000)
                                                                     : NULL;
  }
}
- (CGImageRef)imageAt:(size_t)i {
  @synchronized(self) {
    id image = images[@(i)];
    if (!image) {
      if (kind == GIF || gif)
        image = gif && i < (size_t)gif->count
                    ? (__bridge_transfer id)from_pixels(gif->frames[i].pixels, gif->width, gif->height)
                    : nil;
      else image = kind && i == 0 ? (__bridge_transfer id)decode(data, kind) : nil;
      if (image) images[@(i)] = image;
    }
    return (__bridge CGImageRef)image;
  }
}
@end

static ApxCGImageSource *src(CGImageSourceRef s) { return (__bridge ApxCGImageSource *)s; }
CFTypeID CGImageSourceGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCGImageSource class]; }
CFArrayRef CGImageSourceCopyTypeIdentifiers(void) {
  return (__bridge_retained CFArrayRef) @[ @"public.png", @"public.jpeg", @"com.compuserve.gif" ];
}
CGImageSourceRef CGImageSourceCreateWithData(CFDataRef data, CFDictionaryRef options) {
  if (!data) return NULL;
  ApxCGImageSource *s = [[ApxCGImageSource alloc] init];
  [s load:(__bridge NSData *)data];
  return (__bridge_retained CGImageSourceRef)s;
}
CGImageSourceRef CGImageSourceCreateWithDataProvider(CGDataProviderRef provider, CFDictionaryRef options) {
  NSData *d = (__bridge_transfer NSData *)CGDataProviderCopyData(provider);
  return d ? CGImageSourceCreateWithData((__bridge CFDataRef)d, options) : NULL;
}
CGImageSourceRef CGImageSourceCreateWithURL(CFURLRef url, CFDictionaryRef options) {
  NSData *d = url ? [NSData dataWithContentsOfURL:(__bridge NSURL *)url] : nil;
  return d ? CGImageSourceCreateWithData((__bridge CFDataRef)d, options) : NULL;
}
CGImageSourceRef CGImageSourceCreateIncremental(CFDictionaryRef options) {
  ApxCGImageSource *s = [[ApxCGImageSource alloc] init];
  s->incomplete = YES;
  return (__bridge_retained CGImageSourceRef)s;
}
void CGImageSourceUpdateData(CGImageSourceRef s, CFDataRef data, bool final) {
  if (!s) return;
  [src(s) load:(__bridge NSData *)data];
  src(s)->incomplete = !final;
}
CFStringRef CGImageSourceGetType(CGImageSourceRef s) {
  static const CFStringRef names[] = {NULL, CFSTR("public.png"), CFSTR("public.jpeg"), CFSTR("com.compuserve.gif")};
  return s ? names[src(s)->kind] : NULL;
}
size_t CGImageSourceGetCount(CGImageSourceRef s) {
  return !s ? 0 : src(s)->gif ? src(s)->gif->count : src(s)->kind == PNG || src(s)->kind == JPEG;
}
size_t CGImageSourceGetPrimaryImageIndex(CGImageSourceRef s) { return 0; }
CGImageSourceStatus CGImageSourceGetStatus(CGImageSourceRef s) {
  if (!s || !src(s)->data.length) return kCGImageStatusReadingHeader;
  if (!src(s)->kind) return kCGImageStatusUnknownType;
  return src(s)->incomplete ? kCGImageStatusIncomplete : kCGImageStatusComplete;
}
CGImageSourceStatus CGImageSourceGetStatusAtIndex(CGImageSourceRef s, size_t index) {
  return CGImageSourceGetStatus(s);
}
CGImageRef CGImageSourceCreateImageAtIndex(CGImageSourceRef s, size_t index, CFDictionaryRef options) {
  return s ? CGImageRetain([src(s) imageAt:index]) : NULL;
}
void CGImageSourceRemoveCacheAtIndex(CGImageSourceRef s, size_t index) {
  if (!s) return;
  @synchronized(src(s)) { [src(s)->images removeObjectForKey:@(index)]; }
}
CFDictionaryRef CGImageSourceCopyProperties(CGImageSourceRef s, CFDictionaryRef options) {
  if (!s || !src(s)->kind) return NULL;
  ApxCGImageSource *o = src(s);
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  d[(__bridge id)kCGImagePropertyFileSize] = @(o->data.length);
  if (o->gif)
    d[(__bridge id)(o->kind == GIF ? kCGImagePropertyGIFDictionary : kCGImagePropertyPNGDictionary)] =
        @{(__bridge id)kCGImagePropertyGIFLoopCount : @(o->gif->loops < 0 ? 1 : o->gif->loops)};  // the keys are the same for both
  return (__bridge_retained CFDictionaryRef)[d copy];
}
CFDictionaryRef CGImageSourceCopyPropertiesAtIndex(CGImageSourceRef s, size_t index, CFDictionaryRef options) {
  CGImageRef image = s ? [src(s) imageAt:index] : NULL;
  int w, h;
  bool by_and_by = false, sized = s && size_of(src(s)->data, src(s)->kind, &w, &h, &by_and_by);
  if (!image)
    return !index && sized
               ? (__bridge_retained CFDictionaryRef) @{(__bridge id)kCGImagePropertyPixelWidth : @(w), (__bridge id)kCGImagePropertyPixelHeight : @(h)}
               : NULL;
  ApxCGImageSource *o = src(s);
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  CGImageAlphaInfo a = CGImageGetAlphaInfo(image);
  d[(__bridge id)kCGImagePropertyPixelWidth] = @(CGImageGetWidth(image));
  d[(__bridge id)kCGImagePropertyPixelHeight] = @(CGImageGetHeight(image));
  d[(__bridge id)kCGImagePropertyDepth] = @8;
  d[(__bridge id)kCGImagePropertyColorModel] = (__bridge id)kCGImagePropertyColorModelRGB;
  d[(__bridge id)kCGImagePropertyHasAlpha] =
      @(a != kCGImageAlphaNone && a != kCGImageAlphaNoneSkipLast && a != kCGImageAlphaNoneSkipFirst);
  if (o->kind == JPEG) {
    int turn = jpeg_orientation(o->data.bytes, o->data.length);
    if (turn > 1) {
      d[(__bridge id)kCGImagePropertyOrientation] = @(turn);
      d[(__bridge id)kCGImagePropertyTIFFDictionary] = @{(__bridge id)kCGImagePropertyTIFFOrientation : @(turn)};
    }
  }
  if (o->kind == PNG)
    d[(__bridge id)kCGImagePropertyPNGDictionary] = @{(__bridge id)kCGImagePropertyPNGInterlaceType : @(by_and_by)};
  if (o->kind == JPEG && by_and_by)
    d[(__bridge id)kCGImagePropertyJFIFDictionary] = @{(__bridge id)kCGImagePropertyJFIFIsProgressive : @YES};
  if (o->gif) {
    double delay = o->gif->frames[index].delay;
    d[(__bridge id)(o->kind == GIF ? kCGImagePropertyGIFDictionary : kCGImagePropertyPNGDictionary)] = @{
      (__bridge id)kCGImagePropertyGIFDelayTime : @(delay < 0.02 ? 0.1 : delay),  // as players do with very short ones
      (__bridge id)kCGImagePropertyGIFUnclampedDelayTime : @(delay),
    };
  }
  return (__bridge_retained CFDictionaryRef)[d copy];
}
CGImageRef CGImageSourceCreateThumbnailAtIndex(CGImageSourceRef s, size_t index, CFDictionaryRef options) {
  CGImageRef image = s ? [src(s) imageAt:index] : NULL;
  NSDictionary *o = (__bridge NSDictionary *)options;
  if (!image || !([o[(__bridge id)kCGImageSourceCreateThumbnailFromImageAlways] boolValue] ||
                  [o[(__bridge id)kCGImageSourceCreateThumbnailFromImageIfAbsent] boolValue]))
    return NULL;
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image),
         max = [o[(__bridge id)kCGImageSourceThumbnailMaxPixelSize] unsignedIntegerValue];
  CGFloat k = max && max < (w > h ? w : h) ? (CGFloat)max / (w > h ? w : h) : 1;
  size_t tw = fmax(1, round(w * k)), th = fmax(1, round(h * k));
  int turn = src(s)->kind == JPEG && [o[(__bridge id)kCGImageSourceCreateThumbnailWithTransform] boolValue]
                 ? jpeg_orientation(src(s)->data.bytes, src(s)->data.length)
                 : 1;
  bool aside = turn >= 5;
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef c = CGBitmapContextCreate(NULL, aside ? th : tw, aside ? tw : th, 8, 0, space,
                                         kCGImageAlphaPremultipliedFirst | (uint32_t)kCGBitmapByteOrder32Little);
  CGColorSpaceRelease(space);
  if (!c) return NULL;
  // y up: where the unit square of the picture goes for each EXIF orientation.
  static const CGAffineTransform turns[] = {{1, 0, 0, 1, 0, 0},  {-1, 0, 0, 1, 1, 0},  {-1, 0, 0, -1, 1, 1},
                                            {1, 0, 0, -1, 0, 1}, {0, -1, -1, 0, 1, 1}, {0, -1, 1, 0, 0, 1},
                                            {0, 1, 1, 0, 0, 0},  {0, 1, -1, 0, 1, 0}};
  CGContextScaleCTM(c, aside ? th : tw, aside ? tw : th);
  CGContextConcatCTM(c, turns[turn - 1]);
  CGContextDrawImage(c, CGRectMake(0, 0, 1, 1), image);
  CGImageRef small = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  return small;
}

// ---- CGImageDestination ----

@interface ApxCGImageDestination : NSObject {
 @public
  NSMutableData *out;
  NSURL *url;
  Kind kind;
  size_t room;
  NSMutableArray *images;
  NSMutableArray<NSDictionary *> *properties;  // of each image
  NSDictionary *common;
}
@end
@implementation ApxCGImageDestination
- (CFTypeID)_cfTypeID { return CGImageDestinationGetTypeID(); }
@end
static ApxCGImageDestination *dst(CGImageDestinationRef d) { return (__bridge ApxCGImageDestination *)d; }
CFTypeID CGImageDestinationGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCGImageDestination class]; }
static NSArray *written(void) { return @[ @"public.png", @"public.jpeg", @"com.compuserve.gif" ]; }  // in the order of Kind
CFArrayRef CGImageDestinationCopyTypeIdentifiers(void) { return (__bridge_retained CFArrayRef)written(); }
static CGImageDestinationRef destination(NSMutableData *data, NSURL *url, NSString *type, size_t count) CF_RETURNS_RETAINED {
  NSUInteger at = [written() indexOfObject:type];
  if (at == NSNotFound) {
    apx_gap("CGImageDestination: only PNG, JPEG and GIF are written");
    return NULL;
  }
  if (!count || (count > 1 && at + 1 == JPEG)) return NULL;
  ApxCGImageDestination *d = [[ApxCGImageDestination alloc] init];
  d->out = data;
  d->url = url;
  d->kind = (Kind)(at + 1);
  d->room = count;
  d->images = [NSMutableArray array];
  d->properties = [NSMutableArray array];
  return (__bridge_retained CGImageDestinationRef)d;
}
CGImageDestinationRef CGImageDestinationCreateWithData(CFMutableDataRef data, CFStringRef type, size_t count,
                                                       CFDictionaryRef options) {
  return data && type ? destination((__bridge NSMutableData *)data, nil, (__bridge NSString *)type, count) : NULL;
}
CGImageDestinationRef CGImageDestinationCreateWithURL(CFURLRef url, CFStringRef type, size_t count,
                                                      CFDictionaryRef options) {
  return url && type ? destination(nil, (__bridge NSURL *)url, (__bridge NSString *)type, count) : NULL;
}
void CGImageDestinationSetProperties(CGImageDestinationRef d, CFDictionaryRef properties) {
  if (d) dst(d)->common = [(__bridge NSDictionary *)properties copy];
}
void CGImageDestinationAddImage(CGImageDestinationRef d, CGImageRef image, CFDictionaryRef properties) {
  if (!d || !image) return;
  ApxCGImageDestination *o = dst(d);
  if (o->images.count == o->room) {
    NSLog(@"CGImageDestinationAddImage: the destination was made for %zu image(s)", o->room);
    return;
  }
  [o->images addObject:(__bridge id)image];
  [o->properties addObject:[(__bridge NSDictionary *)properties copy] ?: @{}];
}
void CGImageDestinationAddImageFromSource(CGImageDestinationRef d, CGImageSourceRef s, size_t index,
                                          CFDictionaryRef properties) {
  CGImageRef image = d && s ? [src(s) imageAt:index] : NULL;
  if (!image) return;
  NSMutableDictionary *all = [(__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(s, index, NULL) mutableCopy];
  [all addEntriesFromDictionary:(__bridge NSDictionary *)properties ?: @{}];
  CGImageDestinationAddImage(d, image, (__bridge CFDictionaryRef)all);
}

// A picture as straight rows of premultiplied ARGB, at the size of the whole animation. free() it.
static uint32_t *pixels_of(CGImageRef image, size_t w, size_t h) {
  uint32_t *pixels = calloc(w * h, 4);
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef c = pixels ? CGBitmapContextCreate(pixels, w, h, 8, w * 4, space, kCGImageAlphaPremultipliedFirst | (uint32_t)kCGBitmapByteOrder32Little) : NULL;
  CGColorSpaceRelease(space);
  if (!c) {
    free(pixels);
    return NULL;
  }
  CGContextDrawImage(c, CGRectMake(0, 0, w, h), image);
  CGContextRelease(c);
  return pixels;
}

static NSData *animation(ApxCGImageDestination *o) {
  CGImageRef first = (__bridge CGImageRef)o->images[0];
  NSString *group = (__bridge NSString *)(o->kind == GIF ? kCGImagePropertyGIFDictionary : kCGImagePropertyPNGDictionary);
  NSNumber *loops = o->common[group][(__bridge id)kCGImagePropertyGIFLoopCount];
  int count = (int)o->images.count;
  ApxGif g = {.width = (int)CGImageGetWidth(first), .height = (int)CGImageGetHeight(first), .loops = loops ? loops.intValue : -1};
  g.frames = calloc((size_t)count, sizeof *g.frames);
  if (!g.frames) abort();
  for (; g.count < count; g.count++) {
    NSDictionary *own = o->properties[(NSUInteger)g.count][group];
    NSNumber *delay = own[(__bridge id)kCGImagePropertyGIFUnclampedDelayTime] ?: own[(__bridge id)kCGImagePropertyGIFDelayTime];
    ApxGifFrame *f = &g.frames[g.count];
    f->delay = delay ? delay.doubleValue : 0.1;
    f->pixels = pixels_of((__bridge CGImageRef)o->images[(NSUInteger)g.count], (size_t)g.width, (size_t)g.height);
    if (!f->pixels) break;
  }
  size_t n = 0;
  uint8_t *bytes = g.count < count ? NULL : o->kind == GIF ? ApxGifEncode(&g, &n) : ApxPngEncode(&g, &n);
  for (int i = 0; i < g.count; i++) free(g.frames[i].pixels);
  free(g.frames);
  return bytes ? [NSData dataWithBytesNoCopy:bytes length:n freeWhenDone:YES] : nil;
}

bool CGImageDestinationFinalize(CGImageDestinationRef d) {
  ApxCGImageDestination *o = dst(d);
  if (!o || !o->images.count) return false;
  NSDictionary *own = o->properties[0];
  NSNumber *quality = own[(__bridge id)kCGImageDestinationLossyCompressionQuality]
                          ?: o->common[(__bridge id)kCGImageDestinationLossyCompressionQuality];
  NSNumber *turn = own[(__bridge id)kCGImagePropertyOrientation];
  NSData *file = o->kind == GIF || o->images.count > 1
                     ? animation(o)
                     : ApxImageEncode((__bridge CGImageRef)o->images[0], o->kind == JPEG, quality ? quality.doubleValue : 0.8, turn ? turn.intValue : 1);
  if (!file) return false;
  if (o->url) return [file writeToURL:o->url atomically:YES];
  [o->out appendData:file];
  return true;
}
