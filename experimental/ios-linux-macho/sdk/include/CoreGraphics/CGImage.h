#ifndef CGIMAGE_H
#define CGIMAGE_H
#include <CoreGraphics/CGColorSpace.h>
#include <CoreGraphics/CGDataProvider.h>
#include <CoreGraphics/CGGeometry.h>
typedef enum CGImageAlphaInfo : uint32_t {
  kCGImageAlphaNone, kCGImageAlphaPremultipliedLast, kCGImageAlphaPremultipliedFirst, kCGImageAlphaLast,
  kCGImageAlphaFirst, kCGImageAlphaNoneSkipLast, kCGImageAlphaNoneSkipFirst, kCGImageAlphaOnly
} CGImageAlphaInfo;
typedef enum CGImageByteOrderInfo : uint32_t {
  kCGImageByteOrderMask = 0x7000, kCGImageByteOrderDefault = 0, kCGImageByteOrder16Little = 1 << 12,
  kCGImageByteOrder32Little = 2 << 12, kCGImageByteOrder16Big = 3 << 12, kCGImageByteOrder32Big = 4 << 12
} CGImageByteOrderInfo;
typedef enum CGBitmapInfo : uint32_t {
  kCGBitmapAlphaInfoMask = 0x1F, kCGBitmapFloatInfoMask = 0xF00, kCGBitmapFloatComponents = 1 << 8,
  kCGBitmapByteOrderMask = 0x7000, kCGBitmapByteOrderDefault = 0, kCGBitmapByteOrder16Little = 1 << 12,
  kCGBitmapByteOrder32Little = 2 << 12, kCGBitmapByteOrder16Big = 3 << 12, kCGBitmapByteOrder32Big = 4 << 12
} CGBitmapInfo;
#define kCGBitmapByteOrder16Host kCGBitmapByteOrder16Little
#define kCGBitmapByteOrder32Host kCGBitmapByteOrder32Little
typedef enum CGInterpolationQuality : int32_t {
  kCGInterpolationDefault = 0, kCGInterpolationNone = 1, kCGInterpolationLow = 2, kCGInterpolationMedium = 4,
  kCGInterpolationHigh = 3
} CGInterpolationQuality;
typedef enum CGImagePixelFormatInfo : uint32_t {
  kCGImagePixelFormatMask = 0xF0000, kCGImagePixelFormatPacked = 0, kCGImagePixelFormatRGB555 = 1 << 16, kCGImagePixelFormatRGB565 = 2 << 16,
  kCGImagePixelFormatRGB101010 = 3 << 16, kCGImagePixelFormatRGBCIF10 = 4 << 16,
} CGImagePixelFormatInfo;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGImageGetTypeID(void);
CG_EXTERN CGImageRef CGImageCreate(size_t width, size_t height, size_t bitsPerComponent, size_t bitsPerPixel,
                                   size_t bytesPerRow, CGColorSpaceRef space, CGBitmapInfo bitmapInfo,
                                   CGDataProviderRef provider, const CGFloat *decode, bool shouldInterpolate,
                                   CGColorRenderingIntent intent);
CG_EXTERN CGImageRef CGImageMaskCreate(size_t width, size_t height, size_t bitsPerComponent, size_t bitsPerPixel,
                                       size_t bytesPerRow, CGDataProviderRef provider, const CGFloat *decode,
                                       bool shouldInterpolate);
CG_EXTERN CGImageRef CGImageCreateCopy(CGImageRef image);
CG_EXTERN CGImageRef CGImageCreateCopyWithColorSpace(CGImageRef image, CGColorSpaceRef space);
CG_EXTERN CGImageRef CGImageCreateWithJPEGDataProvider(CGDataProviderRef source, const CGFloat *decode,
                                                       bool shouldInterpolate, CGColorRenderingIntent intent);
CG_EXTERN CGImageRef CGImageCreateWithPNGDataProvider(CGDataProviderRef source, const CGFloat *decode,
                                                      bool shouldInterpolate, CGColorRenderingIntent intent);
CG_EXTERN CGImageRef CGImageCreateWithImageInRect(CGImageRef image, CGRect rect);
CG_EXTERN CGImageRef CGImageCreateWithMask(CGImageRef image, CGImageRef mask);
CG_EXTERN CGImageRef CGImageCreateWithMaskingColors(CGImageRef image, const CGFloat *components);
CG_EXTERN CGImageRef CGImageRetain(CGImageRef image);
CG_EXTERN void CGImageRelease(CGImageRef image);
CG_EXTERN bool CGImageIsMask(CGImageRef image);
CG_EXTERN size_t CGImageGetWidth(CGImageRef image);
CG_EXTERN size_t CGImageGetHeight(CGImageRef image);
CG_EXTERN size_t CGImageGetBitsPerComponent(CGImageRef image);
CG_EXTERN size_t CGImageGetBitsPerPixel(CGImageRef image);
CG_EXTERN size_t CGImageGetBytesPerRow(CGImageRef image);
CG_EXTERN CGColorSpaceRef CGImageGetColorSpace(CGImageRef image);
CG_EXTERN CGImageAlphaInfo CGImageGetAlphaInfo(CGImageRef image);
CG_EXTERN CGBitmapInfo CGImageGetBitmapInfo(CGImageRef image);
CG_EXTERN CGImagePixelFormatInfo CGImageGetPixelFormatInfo(CGImageRef image);
CG_EXTERN CGImageByteOrderInfo CGImageGetByteOrderInfo(CGImageRef image);
CG_EXTERN CGDataProviderRef CGImageGetDataProvider(CGImageRef image);
CG_EXTERN const CGFloat *CGImageGetDecode(CGImageRef image);
CG_EXTERN bool CGImageGetShouldInterpolate(CGImageRef image);
CG_EXTERN CGColorRenderingIntent CGImageGetRenderingIntent(CGImageRef image);
CG_EXTERN CFStringRef CGImageGetUTType(CGImageRef image);
CG_END_AUDITED
#endif
