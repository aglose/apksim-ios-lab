#ifndef CTPARAGRAPHSTYLE_H
#define CTPARAGRAPHSTYLE_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
typedef const struct __CTParagraphStyle *CTParagraphStyleRef;  // an NSParagraphStyle
typedef enum CTTextAlignment : uint8_t {
  kCTTextAlignmentLeft = 0,
  kCTTextAlignmentRight = 1,
  kCTTextAlignmentCenter = 2,
  kCTTextAlignmentJustified = 3,
  kCTTextAlignmentNatural = 4,
  kCTLeftTextAlignment = kCTTextAlignmentLeft,
  kCTRightTextAlignment = kCTTextAlignmentRight,
  kCTCenterTextAlignment = kCTTextAlignmentCenter,
  kCTJustifiedTextAlignment = kCTTextAlignmentJustified,
  kCTNaturalTextAlignment = kCTTextAlignmentNatural,
} CTTextAlignment;
typedef enum CTLineBreakMode : uint8_t {
  kCTLineBreakByWordWrapping = 0,
  kCTLineBreakByCharWrapping = 1,
  kCTLineBreakByClipping = 2,
  kCTLineBreakByTruncatingHead = 3,
  kCTLineBreakByTruncatingTail = 4,
  kCTLineBreakByTruncatingMiddle = 5,
} CTLineBreakMode;
typedef enum CTWritingDirection : int8_t {
  kCTWritingDirectionNatural = -1,
  kCTWritingDirectionLeftToRight = 0,
  kCTWritingDirectionRightToLeft = 1,
} CTWritingDirection;
typedef enum CTParagraphStyleSpecifier : uint32_t {
  kCTParagraphStyleSpecifierAlignment = 0,
  kCTParagraphStyleSpecifierFirstLineHeadIndent = 1,
  kCTParagraphStyleSpecifierHeadIndent = 2,
  kCTParagraphStyleSpecifierTailIndent = 3,
  kCTParagraphStyleSpecifierTabStops = 4,
  kCTParagraphStyleSpecifierDefaultTabInterval = 5,
  kCTParagraphStyleSpecifierLineBreakMode = 6,
  kCTParagraphStyleSpecifierLineHeightMultiple = 7,
  kCTParagraphStyleSpecifierMaximumLineHeight = 8,
  kCTParagraphStyleSpecifierMinimumLineHeight = 9,
  kCTParagraphStyleSpecifierLineSpacing = 10,
  kCTParagraphStyleSpecifierParagraphSpacing = 11,
  kCTParagraphStyleSpecifierParagraphSpacingBefore = 12,
  kCTParagraphStyleSpecifierBaseWritingDirection = 13,
  kCTParagraphStyleSpecifierMaximumLineSpacing = 14,
  kCTParagraphStyleSpecifierMinimumLineSpacing = 15,
  kCTParagraphStyleSpecifierLineSpacingAdjustment = 16,
  kCTParagraphStyleSpecifierLineBoundsOptions = 17,
  kCTParagraphStyleSpecifierCount,
} CTParagraphStyleSpecifier;
typedef struct CTParagraphStyleSetting {
  CTParagraphStyleSpecifier spec;
  size_t valueSize;
  const void *value;
} CTParagraphStyleSetting;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTParagraphStyleGetTypeID(void);
CG_EXTERN CTParagraphStyleRef CTParagraphStyleCreate(const CTParagraphStyleSetting *settings, size_t settingCount);
CG_EXTERN CTParagraphStyleRef CTParagraphStyleCreateCopy(CTParagraphStyleRef paragraphStyle);
CG_EXTERN bool CTParagraphStyleGetValueForSpecifier(CTParagraphStyleRef paragraphStyle, CTParagraphStyleSpecifier spec,
                                                    size_t valueBufferSize, void *valueBuffer);
CG_END_AUDITED
#endif
