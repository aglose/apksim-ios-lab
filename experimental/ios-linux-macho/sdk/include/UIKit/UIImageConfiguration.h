#ifndef UIIMAGECONFIGURATION_H
#define UIIMAGECONFIGURATION_H
#import <UIKit/UIColor.h>
#import <UIKit/UIFont.h>
typedef NS_ENUM(NSInteger, UIImageSymbolScale) {
  UIImageSymbolScaleDefault = -1,
  UIImageSymbolScaleUnspecified = 0,
  UIImageSymbolScaleSmall = 1,
  UIImageSymbolScaleMedium,
  UIImageSymbolScaleLarge,
};
typedef NS_ENUM(NSInteger, UIImageSymbolWeight) {
  UIImageSymbolWeightUnspecified = 0,
  UIImageSymbolWeightUltraLight = 1,
  UIImageSymbolWeightThin,
  UIImageSymbolWeightLight,
  UIImageSymbolWeightRegular,
  UIImageSymbolWeightMedium,
  UIImageSymbolWeightSemibold,
  UIImageSymbolWeightBold,
  UIImageSymbolWeightHeavy,
  UIImageSymbolWeightBlack,
};
UIKIT_EXTERN UIFontWeight UIFontWeightForImageSymbolWeight(UIImageSymbolWeight symbolWeight);
UIKIT_EXTERN UIImageSymbolWeight UIImageSymbolWeightForFontWeight(UIFontWeight fontWeight);

@interface UIImageConfiguration : NSObject <NSCopying, NSSecureCoding>
@property(nonatomic, readonly) UITraitCollection *traitCollection;
- (instancetype)configurationWithTraitCollection:(UITraitCollection *)traitCollection;
- (instancetype)configurationByApplyingConfiguration:(UIImageConfiguration *)otherConfiguration;
@end

@interface UIImageSymbolConfiguration : UIImageConfiguration
@property(class, nonatomic, readonly) UIImageSymbolConfiguration *unspecifiedConfiguration;
+ (instancetype)configurationWithScale:(UIImageSymbolScale)scale;
+ (instancetype)configurationWithPointSize:(CGFloat)pointSize;
+ (instancetype)configurationWithWeight:(UIImageSymbolWeight)weight;
+ (instancetype)configurationWithPointSize:(CGFloat)pointSize weight:(UIImageSymbolWeight)weight;
+ (instancetype)configurationWithPointSize:(CGFloat)pointSize
                                    weight:(UIImageSymbolWeight)weight
                                     scale:(UIImageSymbolScale)scale;
+ (instancetype)configurationWithTextStyle:(UIFontTextStyle)textStyle;
+ (instancetype)configurationWithTextStyle:(UIFontTextStyle)textStyle scale:(UIImageSymbolScale)scale;
+ (instancetype)configurationWithFont:(UIFont *)font;
+ (instancetype)configurationWithFont:(UIFont *)font scale:(UIImageSymbolScale)scale;
+ (instancetype)configurationWithHierarchicalColor:(UIColor *)hierarchicalColor;
+ (instancetype)configurationWithPaletteColors:(NSArray<UIColor *> *)paletteColors;
+ (instancetype)configurationPreferringMulticolor;
+ (instancetype)configurationPreferringMonochrome;
- (instancetype)configurationWithoutTextStyle;
- (instancetype)configurationWithoutScale;
- (instancetype)configurationWithoutWeight;
- (instancetype)configurationWithoutPointSizeAndWeight;
- (BOOL)isEqualToConfiguration:(UIImageSymbolConfiguration *)otherConfiguration;
@end
#endif
