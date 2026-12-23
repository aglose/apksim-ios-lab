#ifndef CTFRAMESETTER_H
#define CTFRAMESETTER_H
#include <CoreText/CTFrame.h>
#include <CoreText/CTTypesetter.h>
typedef const struct __CTFramesetter *CTFramesetterRef;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTFramesetterGetTypeID(void);
CG_EXTERN CTFramesetterRef CTFramesetterCreateWithAttributedString(CFAttributedStringRef attrString);
CG_EXTERN CTFrameRef CTFramesetterCreateFrame(CTFramesetterRef framesetter, CFRange stringRange, CGPathRef path,
                                             CFDictionaryRef frameAttributes);
CG_EXTERN CGSize CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterRef framesetter, CFRange stringRange,
                                                             CFDictionaryRef frameAttributes, CGSize constraints,
                                                             CFRange *fitRange);
CG_EXTERN CTTypesetterRef CTFramesetterGetTypesetter(CTFramesetterRef framesetter);
CG_END_AUDITED
#endif
