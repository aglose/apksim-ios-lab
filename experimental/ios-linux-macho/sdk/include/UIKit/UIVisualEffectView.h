#ifndef APX_UIVISUALEFFECTVIEW_H
#define APX_UIVISUALEFFECTVIEW_H
#import <UIKit/UIView.h>
typedef NS_ENUM(NSInteger, UIBlurEffectStyle) {
  UIBlurEffectStyleExtraLight, UIBlurEffectStyleLight, UIBlurEffectStyleDark, UIBlurEffectStyleRegular = 4,
  UIBlurEffectStyleProminent = 5, UIBlurEffectStyleSystemUltraThinMaterial = 6, UIBlurEffectStyleSystemThinMaterial,
  UIBlurEffectStyleSystemMaterial, UIBlurEffectStyleSystemThickMaterial, UIBlurEffectStyleSystemChromeMaterial,
  UIBlurEffectStyleSystemUltraThinMaterialLight, UIBlurEffectStyleSystemThinMaterialLight, UIBlurEffectStyleSystemMaterialLight,
  UIBlurEffectStyleSystemThickMaterialLight, UIBlurEffectStyleSystemChromeMaterialLight,
  UIBlurEffectStyleSystemUltraThinMaterialDark, UIBlurEffectStyleSystemThinMaterialDark, UIBlurEffectStyleSystemMaterialDark,
  UIBlurEffectStyleSystemThickMaterialDark, UIBlurEffectStyleSystemChromeMaterialDark,
};
typedef NS_ENUM(NSInteger, UIVibrancyEffectStyle) {
  UIVibrancyEffectStyleLabel, UIVibrancyEffectStyleSecondaryLabel, UIVibrancyEffectStyleTertiaryLabel,
  UIVibrancyEffectStyleQuaternaryLabel, UIVibrancyEffectStyleFill, UIVibrancyEffectStyleSecondaryFill,
  UIVibrancyEffectStyleTertiaryFill, UIVibrancyEffectStyleSeparator,
};
@interface UIVisualEffect : NSObject <NSCopying, NSSecureCoding>
@end
@interface UIBlurEffect : UIVisualEffect
+ (UIBlurEffect *)effectWithStyle:(UIBlurEffectStyle)style;
@end
@interface UIVibrancyEffect : UIVisualEffect
+ (UIVibrancyEffect *)effectForBlurEffect:(UIBlurEffect *)blurEffect;
+ (UIVibrancyEffect *)effectForBlurEffect:(UIBlurEffect *)blurEffect style:(UIVibrancyEffectStyle)style;
@end
@interface UIVisualEffectView : UIView <NSSecureCoding>
@property (nonatomic, strong, readonly) UIView *contentView;
@property (nonatomic, copy) UIVisualEffect *effect;
- (instancetype)initWithEffect:(UIVisualEffect *)effect;
@end
#endif
