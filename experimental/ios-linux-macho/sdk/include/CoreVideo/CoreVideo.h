#ifndef APX_COREVIDEO_H
#define APX_COREVIDEO_H
#include <CoreFoundation/CoreFoundation.h>
typedef struct CF_BRIDGED_TYPE(id) __CVBuffer *CVBufferRef;
typedef CVBufferRef CVImageBufferRef;
typedef CVImageBufferRef CVPixelBufferRef;
typedef int32_t CVReturn;
enum {
  kCVReturnSuccess = 0,
  kCVPixelFormatType_32BGRA = 'BGRA',
  kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange = '420v',
  kCVPixelFormatType_420YpCbCr8BiPlanarFullRange = '420f',
};
CF_ASSUME_NONNULL_BEGIN
CF_EXTERN_C_BEGIN
extern const CFStringRef kCVPixelBufferPixelFormatTypeKey, kCVPixelBufferWidthKey, kCVPixelBufferHeightKey;
CF_EXTERN_C_END
CF_ASSUME_NONNULL_END
#endif
