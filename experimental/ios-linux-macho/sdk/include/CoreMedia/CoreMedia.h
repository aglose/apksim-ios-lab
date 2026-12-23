#ifndef APX_COREMEDIA_H
#define APX_COREMEDIA_H
#include <CoreMedia/CMTime.h>
// Nothing makes sample buffers here (there is no camera and no decoder), so there is only the type.
typedef struct CF_BRIDGED_TYPE(id) opaqueCMSampleBuffer *CMSampleBufferRef;
typedef const struct CF_BRIDGED_TYPE(id) opaqueCMFormatDescription *CMFormatDescriptionRef;
typedef struct { int32_t width, height; } CMVideoDimensions;
#endif
