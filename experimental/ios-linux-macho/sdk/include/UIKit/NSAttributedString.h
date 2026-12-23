#ifndef UIKIT_NSATTRIBUTEDSTRING_H
#define UIKIT_NSATTRIBUTEDSTRING_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/NSParagraphStyle.h>
#import <UIKit/UIKitDefines.h>
UIKIT_EXTERN NSAttributedStringKey const NSFontAttributeName, NSParagraphStyleAttributeName,
    NSForegroundColorAttributeName, NSBackgroundColorAttributeName, NSLigatureAttributeName, NSKernAttributeName,
    NSTrackingAttributeName, NSStrikethroughStyleAttributeName, NSUnderlineStyleAttributeName, NSStrokeColorAttributeName,
    NSStrokeWidthAttributeName, NSShadowAttributeName, NSTextEffectAttributeName, NSAttachmentAttributeName,
    NSLinkAttributeName, NSBaselineOffsetAttributeName, NSUnderlineColorAttributeName, NSStrikethroughColorAttributeName,
    NSObliquenessAttributeName, NSExpansionAttributeName, NSWritingDirectionAttributeName,
    NSVerticalGlyphFormAttributeName;
typedef NS_OPTIONS(NSInteger, NSUnderlineStyle) {
  NSUnderlineStyleNone = 0x00,
  NSUnderlineStyleSingle = 0x01,
  NSUnderlineStyleThick = 0x02,
  NSUnderlineStyleDouble = 0x09,
  NSUnderlineStylePatternSolid = 0x0000,
  NSUnderlineStylePatternDot = 0x0100,
  NSUnderlineStylePatternDash = 0x0200,
  NSUnderlineStylePatternDashDot = 0x0300,
  NSUnderlineStylePatternDashDotDot = 0x0400,
  NSUnderlineStyleByWord = 0x8000,
};
typedef NS_ENUM(NSInteger, NSWritingDirectionFormatType) {
  NSWritingDirectionEmbedding = 0 << 1,
  NSWritingDirectionOverride = 1 << 1,
};
typedef NSString *NSTextEffectStyle NS_TYPED_ENUM;
UIKIT_EXTERN NSTextEffectStyle const NSTextEffectLetterpressStyle;

typedef NSString *NSAttributedStringDocumentType NS_TYPED_ENUM;
typedef NSString *NSAttributedStringDocumentAttributeKey NS_TYPED_ENUM;
typedef NSString *NSAttributedStringDocumentReadingOptionKey NS_TYPED_ENUM;
UIKIT_EXTERN NSAttributedStringDocumentType const NSPlainTextDocumentType, NSRTFTextDocumentType, NSRTFDTextDocumentType,
    NSHTMLTextDocumentType;
UIKIT_EXTERN NSAttributedStringDocumentAttributeKey const NSDocumentTypeDocumentAttribute,
    NSCharacterEncodingDocumentAttribute, NSDefaultAttributesDocumentAttribute;
UIKIT_EXTERN NSAttributedStringDocumentReadingOptionKey const NSDocumentTypeDocumentOption,
    NSDefaultAttributesDocumentOption, NSCharacterEncodingDocumentOption;

@interface NSAttributedString (NSAttributedStringDocumentFormats)
// Plain text and a useful subset of HTML (b, i, u, s, br, p, h1-h6, a, font colour, lists); RTF is a gap.
- (instancetype)initWithData:(NSData *)data
                     options:(NSDictionary<NSAttributedStringDocumentReadingOptionKey, id> *)options
          documentAttributes:(NSDictionary<NSAttributedStringDocumentAttributeKey, id> **)dict
                       error:(NSError **)error;
@end
#endif
