#ifndef CTTYPESETTER_H
#define CTTYPESETTER_H
#include <CoreText/CTLine.h>
typedef const struct __CTTypesetter *CTTypesetterRef;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTTypesetterGetTypeID(void);
CG_EXTERN CTTypesetterRef CTTypesetterCreateWithAttributedString(CFAttributedStringRef string);
CG_EXTERN CTLineRef CTTypesetterCreateLine(CTTypesetterRef typesetter, CFRange stringRange);
CG_EXTERN CFIndex CTTypesetterSuggestLineBreak(CTTypesetterRef typesetter, CFIndex startIndex, double width);
CG_EXTERN CFIndex CTTypesetterSuggestClusterBreak(CTTypesetterRef typesetter, CFIndex startIndex, double width);
CG_END_AUDITED
#endif
