// vImage's way between CGImage and buffers. An image is drawn as 32-bit sRGB and put in the layout asked for from there.
#include <Accelerate/Accelerate.h>
#include <stdlib.h>
#include <string.h>
#include "apx.h"

vImage_Error vImageBuffer_Init(vImage_Buffer *b, vImagePixelCount height, vImagePixelCount width, uint32_t bits, vImage_Flags flags) {
  if (!b) return kvImageNullPointerArgument;
  size_t row = ((width * bits + 7) / 8 + 63) & ~(size_t)63;
  *b = (vImage_Buffer){NULL, height, width, row};
  if (flags & kvImageNoAllocate) return 64;  // the alignment that is best
  b->data = malloc(row * height ?: 1);
  return b->data ? kvImageNoError : kvImageMemoryAllocationError;
}

typedef struct { int channels, alpha, color, premultiplied, bytes, swapped; } Layout;  // where alpha and the first color are; -1: none
static bool layout(const vImage_CGImageFormat *f, Layout *l) {
  CGImageAlphaInfo a = f->bitmapInfo & kCGBitmapAlphaInfoMask;
  uint32_t order = f->bitmapInfo & kCGBitmapByteOrderMask;
  bool gray = f->colorSpace && CGColorSpaceGetNumberOfComponents(f->colorSpace) == 1, first = a == kCGImageAlphaFirst || a == kCGImageAlphaPremultipliedFirst;
  l->bytes = (int)f->bitsPerComponent / 8;
  l->channels = l->bytes ? (int)(f->bitsPerPixel / f->bitsPerComponent) : 0;
  l->premultiplied = a == kCGImageAlphaPremultipliedFirst || a == kCGImageAlphaPremultipliedLast;
  l->swapped = order == kCGBitmapByteOrder32Little || order == kCGBitmapByteOrder16Little;
  int colors = a == kCGImageAlphaOnly ? 0 : gray ? 1 : 3;
  l->alpha = a == kCGImageAlphaOnly || first ? 0 : a == kCGImageAlphaLast || a == kCGImageAlphaPremultipliedLast ? colors : -1;
  l->color = !colors ? -1 : first || a == kCGImageAlphaNoneSkipFirst ? 1 : 0;
  return (l->bytes == 1 || l->bytes == 2 || (l->bytes == 4 && f->bitmapInfo & kCGBitmapFloatComponents)) && f->bitsPerPixel % f->bitsPerComponent == 0 &&
         l->channels <= 4 && l->channels >= colors + (l->alpha >= 0) && (order != kCGBitmapByteOrder32Little || l->bytes * l->channels == 4 || l->bytes == 4);
}
static void put(uint8_t *pixel, const Layout *l, int channel, float v) {
  if (l->bytes == 1) pixel[l->swapped ? 3 - channel : channel] = (uint8_t)(v * 255 + 0.5f);
  else if (l->bytes == 2) {
    uint16_t u = (uint16_t)(v * 65535 + 0.5f);
    if (!l->swapped) u = __builtin_bswap16(u);
    memcpy(pixel + channel * 2, &u, 2);
  } else {
    uint32_t u;
    memcpy(&u, &v, 4);
    if (!l->swapped) u = __builtin_bswap32(u);
    memcpy(pixel + channel * 4, &u, 4);
  }
}
vImage_Error vImageBuffer_InitWithCGImage(vImage_Buffer *b, vImage_CGImageFormat *f, const CGFloat *background, CGImageRef image, vImage_Flags flags) {
  if (!b || !f || !image) return kvImageNullPointerArgument;
  if (!f->bitsPerComponent && !f->bitsPerPixel) {  // an empty format takes the image's own
    f->bitsPerComponent = (uint32_t)CGImageGetBitsPerComponent(image);
    f->bitsPerPixel = (uint32_t)CGImageGetBitsPerPixel(image);
    f->colorSpace = CGColorSpaceRetain(CGImageGetColorSpace(image));
    f->bitmapInfo = CGImageGetBitmapInfo(image);
  }
  Layout l;
  if (!layout(f, &l)) return kvImageInvalidImageFormat;
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  vImage_Error e = kvImageNoError;
  if (!(flags & kvImageNoAllocate)) e = vImageBuffer_Init(b, h, w, f->bitsPerPixel, 0);
  else if (!b->data || b->width != w || b->height != h) e = kvImageBufferSizeMismatch;
  if (e) return e;
  CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
  uint8_t *drawn = calloc(w * h ?: 1, 4);
  CGContextRef c = drawn ? CGBitmapContextCreate(drawn, w, h, 8, w * 4, rgb, kCGImageAlphaPremultipliedLast) : NULL;
  CGColorSpaceRelease(rgb);
  if (!c) {
    free(drawn);
    if (!(flags & kvImageNoAllocate)) { free(b->data); b->data = NULL; }
    return kvImageMemoryAllocationError;
  }
  CGRect all = CGRectMake(0, 0, w, h);
  if (l.alpha < 0 && background) {
    CGContextSetRGBFillColor(c, background[0], background[1], background[2], 1);
    CGContextFillRect(c, all);
  }
  CGContextDrawImage(c, all, image);
  CGContextRelease(c);
  bool gray = l.color >= 0 && l.channels - (l.alpha >= 0) < 3;
  size_t size = (size_t)(l.channels * l.bytes);
  for (size_t y = 0; y < h; y++) {
    const uint8_t *p = drawn + y * w * 4;
    uint8_t *q = (uint8_t *)b->data + y * b->rowBytes;
    memset(q, 255, w * size);
    for (size_t x = 0; x < w; x++, p += 4, q += size) {
      float v[3], a = p[3] / 255.0f;
      for (int i = 0; i < 3; i++) v[i] = l.premultiplied || l.alpha < 0 ? p[i] / 255.0f : p[3] ? (p[i] > p[3] ? 1 : (float)p[i] / p[3]) : 0;
      if (l.alpha >= 0) put(q, &l, l.alpha, a);
      if (gray) put(q, &l, l.color, 0.2126f * v[0] + 0.7152f * v[1] + 0.0722f * v[2]);
      else if (l.color >= 0)
        for (int i = 0; i < 3; i++) put(q, &l, l.color + i, v[i]);
    }
  }
  free(drawn);
  return kvImageNoError;
}

typedef struct { void (*callback)(void *, void *); void *user; } Owner;
static void let_go(void *info, const void *data, size_t size) {
  Owner *o = info;
  if (o->callback) o->callback(o->user, (void *)data);
  else free((void *)data);
  free(o);
}
CGImageRef vImageCreateCGImageFromBuffer(const vImage_Buffer *b, const vImage_CGImageFormat *f, void (*callback)(void *, void *), void *user,
                                         vImage_Flags flags, vImage_Error *error) {
  vImage_Error none;
  if (!error) error = &none;
  if (!b || !b->data || !f) { *error = kvImageNullPointerArgument; return NULL; }
  size_t bytes = b->rowBytes * b->height;
  void *data = b->data;
  Owner *o = calloc(1, sizeof *o);
  if (flags & kvImageNoAllocate) *o = (Owner){callback, user};  // the image takes the buffer
  else {
    data = malloc(bytes);
    memcpy(data, b->data, bytes);
  }
  CGDataProviderRef provider = CGDataProviderCreateWithData(o, data, bytes, let_go);
  CGColorSpaceRef space = f->colorSpace ? CGColorSpaceRetain(f->colorSpace) : CGColorSpaceCreateDeviceRGB();
  CGImageRef image = CGImageCreate(b->width, b->height, f->bitsPerComponent, f->bitsPerPixel, b->rowBytes, space, f->bitmapInfo, provider, f->decode,
                                   false, f->renderingIntent);
  CGColorSpaceRelease(space);
  CGDataProviderRelease(provider);
  *error = image ? kvImageNoError : kvImageInvalidImageFormat;
  return image;
}
