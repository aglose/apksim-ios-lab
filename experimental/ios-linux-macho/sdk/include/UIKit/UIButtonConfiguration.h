#ifndef APX_UIBUTTONCONFIGURATION_H
#define APX_UIBUTTONCONFIGURATION_H
#import <UIKit/UIGeometry.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
#import <UIKit/NSParagraphStyle.h>
@class UIButton, UIView, UIVisualEffect;
typedef NS_ENUM(NSInteger, UIButtonConfigurationSize) {
  UIButtonConfigurationSizeMedium, UIButtonConfigurationSizeSmall, UIButtonConfigurationSizeMini, UIButtonConfigurationSizeLarge,
};
typedef NS_ENUM(NSInteger, UIButtonConfigurationTitleAlignment) {
  UIButtonConfigurationTitleAlignmentAutomatic, UIButtonConfigurationTitleAlignmentLeading,
  UIButtonConfigurationTitleAlignmentCenter, UIButtonConfigurationTitleAlignmentTrailing,
};
typedef NS_ENUM(NSInteger, UIButtonConfigurationCornerStyle) {
  UIButtonConfigurationCornerStyleFixed = -1, UIButtonConfigurationCornerStyleDynamic, UIButtonConfigurationCornerStyleSmall,
  UIButtonConfigurationCornerStyleMedium, UIButtonConfigurationCornerStyleLarge, UIButtonConfigurationCornerStyleCapsule,
};
typedef UIColor * (^UIConfigurationColorTransformer)(UIColor *color);
typedef NSDictionary<NSAttributedStringKey, id> * (^UIConfigurationTextAttributesTransformer)(
    NSDictionary<NSAttributedStringKey, id> *textAttributes);
@interface UIBackgroundConfiguration : NSObject <NSCopying>
+ (instancetype)clearConfiguration;
+ (instancetype)listPlainCellConfiguration;
+ (instancetype)listGroupedCellConfiguration;
+ (instancetype)listPlainHeaderFooterConfiguration;
+ (instancetype)listGroupedHeaderFooterConfiguration;
@property (nonatomic, strong) UIView *customView;
@property (nonatomic) CGFloat cornerRadius;
@property (nonatomic) NSDirectionalEdgeInsets backgroundInsets;
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic, copy) UIConfigurationColorTransformer backgroundColorTransformer;
@property (nonatomic, copy) UIVisualEffect *visualEffect;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIColor *strokeColor;
@property (nonatomic) CGFloat strokeWidth, strokeOutset;
@end
@interface UIButtonConfiguration : NSObject <NSCopying>
+ (instancetype)plainButtonConfiguration;
+ (instancetype)tintedButtonConfiguration;
+ (instancetype)grayButtonConfiguration;
+ (instancetype)filledButtonConfiguration;
+ (instancetype)borderlessButtonConfiguration;
+ (instancetype)borderedButtonConfiguration;
+ (instancetype)borderedTintedButtonConfiguration;
+ (instancetype)borderedProminentButtonConfiguration;
- (instancetype)updatedConfigurationForButton:(UIButton *)button;
@property (nonatomic, strong) UIBackgroundConfiguration *background;
@property (nonatomic) UIButtonConfigurationCornerStyle cornerStyle;
@property (nonatomic) UIButtonConfigurationSize buttonSize;
@property (nonatomic, strong) UIColor *baseForegroundColor, *baseBackgroundColor;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, copy) UIConfigurationColorTransformer imageColorTransformer;
@property (nonatomic, copy) UIImageSymbolConfiguration *preferredSymbolConfigurationForImage;
@property (nonatomic) BOOL showsActivityIndicator;
@property (nonatomic, copy) NSString *title, *subtitle;
@property (nonatomic, copy) NSAttributedString *attributedTitle, *attributedSubtitle;
@property (nonatomic, copy) UIConfigurationTextAttributesTransformer titleTextAttributesTransformer, subtitleTextAttributesTransformer;
@property (nonatomic) NSLineBreakMode titleLineBreakMode, subtitleLineBreakMode;
@property (nonatomic) NSDirectionalEdgeInsets contentInsets;
- (void)setDefaultContentInsets;
@property (nonatomic) NSDirectionalRectEdge imagePlacement;
@property (nonatomic) CGFloat imagePadding, titlePadding;
@property (nonatomic) UIButtonConfigurationTitleAlignment titleAlignment;
@property (nonatomic) BOOL automaticallyUpdateForSelection;
@end
#endif
