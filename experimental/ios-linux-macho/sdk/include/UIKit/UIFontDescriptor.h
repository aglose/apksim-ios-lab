#ifndef UIFONTDESCRIPTOR_H
#define UIFONTDESCRIPTOR_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UITraitCollection;
typedef NS_OPTIONS(uint32_t, UIFontDescriptorSymbolicTraits) {
  UIFontDescriptorTraitItalic = 1u << 0,
  UIFontDescriptorTraitBold = 1u << 1,
  UIFontDescriptorTraitExpanded = 1u << 5,
  UIFontDescriptorTraitCondensed = 1u << 6,
  UIFontDescriptorTraitMonoSpace = 1u << 10,
  UIFontDescriptorTraitVertical = 1u << 11,
  UIFontDescriptorTraitUIOptimized = 1u << 12,
  UIFontDescriptorTraitTightLeading = 1u << 15,
  UIFontDescriptorTraitLooseLeading = 1u << 16,
  UIFontDescriptorClassMask = 0xF0000000,
};
typedef NSString *UIFontTextStyle NS_TYPED_ENUM;
typedef NSString *UIFontDescriptorAttributeName NS_TYPED_ENUM;
typedef NSString *UIFontDescriptorTraitKey NS_TYPED_ENUM;
typedef NSString *UIFontDescriptorFeatureKey NS_TYPED_ENUM;
typedef NSString *UIFontDescriptorSystemDesign NS_TYPED_ENUM;
typedef CGFloat UIFontWeight NS_TYPED_EXTENSIBLE_ENUM;
typedef CGFloat UIFontWidth NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UIFontDescriptorSystemDesign const UIFontDescriptorSystemDesignDefault, UIFontDescriptorSystemDesignRounded,
    UIFontDescriptorSystemDesignSerif, UIFontDescriptorSystemDesignMonospaced;

@interface UIFontDescriptor : NSObject <NSCopying, NSSecureCoding>
@property(nonatomic, readonly) NSString *postscriptName;
@property(nonatomic, readonly) CGFloat pointSize;
@property(nonatomic, readonly) CGAffineTransform matrix;
@property(nonatomic, readonly) UIFontDescriptorSymbolicTraits symbolicTraits;
@property(nonatomic, readonly) NSDictionary<UIFontDescriptorAttributeName, id> *fontAttributes;
- (id)objectForKey:(UIFontDescriptorAttributeName)attribute;
- (NSArray<UIFontDescriptor *> *)matchingFontDescriptorsWithMandatoryKeys:(NSSet<UIFontDescriptorAttributeName> *)mandatoryKeys;
+ (UIFontDescriptor *)fontDescriptorWithFontAttributes:(NSDictionary<UIFontDescriptorAttributeName, id> *)attributes;
+ (UIFontDescriptor *)fontDescriptorWithName:(NSString *)fontName size:(CGFloat)size;
+ (UIFontDescriptor *)fontDescriptorWithName:(NSString *)fontName matrix:(CGAffineTransform)matrix;
+ (UIFontDescriptor *)preferredFontDescriptorWithTextStyle:(UIFontTextStyle)style;
+ (UIFontDescriptor *)preferredFontDescriptorWithTextStyle:(UIFontTextStyle)style
                            compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
- (instancetype)initWithFontAttributes:(NSDictionary<UIFontDescriptorAttributeName, id> *)attributes;
- (UIFontDescriptor *)fontDescriptorByAddingAttributes:(NSDictionary<UIFontDescriptorAttributeName, id> *)attributes;
- (UIFontDescriptor *)fontDescriptorWithSymbolicTraits:(UIFontDescriptorSymbolicTraits)symbolicTraits;
- (UIFontDescriptor *)fontDescriptorWithSize:(CGFloat)newPointSize;
- (UIFontDescriptor *)fontDescriptorWithMatrix:(CGAffineTransform)matrix;
- (UIFontDescriptor *)fontDescriptorWithFace:(NSString *)newFace;
- (UIFontDescriptor *)fontDescriptorWithFamily:(NSString *)newFamily;
- (UIFontDescriptor *)fontDescriptorWithDesign:(UIFontDescriptorSystemDesign)design;
@end

UIKIT_EXTERN UIFontDescriptorAttributeName const UIFontDescriptorFamilyAttribute, UIFontDescriptorNameAttribute,
    UIFontDescriptorFaceAttribute, UIFontDescriptorSizeAttribute, UIFontDescriptorVisibleNameAttribute,
    UIFontDescriptorMatrixAttribute, UIFontDescriptorCharacterSetAttribute, UIFontDescriptorCascadeListAttribute,
    UIFontDescriptorTraitsAttribute, UIFontDescriptorFixedAdvanceAttribute, UIFontDescriptorFeatureSettingsAttribute,
    UIFontDescriptorTextStyleAttribute;
UIKIT_EXTERN UIFontDescriptorTraitKey const UIFontSymbolicTrait, UIFontWeightTrait, UIFontWidthTrait, UIFontSlantTrait;
UIKIT_EXTERN UIFontDescriptorFeatureKey const UIFontFeatureTypeIdentifierKey, UIFontFeatureSelectorIdentifierKey;
UIKIT_EXTERN UIFontTextStyle const UIFontTextStyleExtraLargeTitle, UIFontTextStyleExtraLargeTitle2,
    UIFontTextStyleLargeTitle, UIFontTextStyleTitle1, UIFontTextStyleTitle2, UIFontTextStyleTitle3,
    UIFontTextStyleHeadline, UIFontTextStyleSubheadline, UIFontTextStyleBody, UIFontTextStyleCallout,
    UIFontTextStyleFootnote, UIFontTextStyleCaption1, UIFontTextStyleCaption2;
#endif
