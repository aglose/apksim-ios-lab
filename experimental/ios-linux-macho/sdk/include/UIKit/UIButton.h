#ifndef APX_UIBUTTON_H
#define APX_UIBUTTON_H
#import <UIKit/UIControl.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIFont.h>
#import <UIKit/UIImage.h>
#import <UIKit/UIImageView.h>
#import <UIKit/UILabel.h>
#import <UIKit/UIMenu.h>
#import <UIKit/UIButtonConfiguration.h>
typedef NS_ENUM(NSInteger, UIButtonType) {
  UIButtonTypeCustom = 0, UIButtonTypeSystem, UIButtonTypeDetailDisclosure, UIButtonTypeInfoLight, UIButtonTypeInfoDark,
  UIButtonTypeContactAdd, UIButtonTypePlain, UIButtonTypeClose, UIButtonTypeRoundedRect = UIButtonTypeSystem,
};
typedef NS_ENUM(NSInteger, UIButtonRole) { UIButtonRoleNormal, UIButtonRolePrimary, UIButtonRoleCancel, UIButtonRoleDestructive };
@class UIButton;
typedef void (^UIButtonConfigurationUpdateHandler)(__kindof UIButton *button);
@interface UIButton : UIControl <NSCoding>
- (instancetype)initWithFrame:(CGRect)frame;
- (instancetype)initWithFrame:(CGRect)frame primaryAction:(UIAction *)primaryAction;
- (instancetype)initWithCoder:(NSCoder *)coder;
+ (instancetype)systemButtonWithImage:(UIImage *)image target:(id)target action:(SEL)action;
+ (instancetype)systemButtonWithPrimaryAction:(UIAction *)primaryAction;
+ (instancetype)buttonWithType:(UIButtonType)buttonType;
+ (instancetype)buttonWithType:(UIButtonType)buttonType primaryAction:(UIAction *)primaryAction;
+ (instancetype)buttonWithConfiguration:(UIButtonConfiguration *)configuration primaryAction:(UIAction *)primaryAction;
@property (nonatomic, copy) UIButtonConfiguration *configuration;
- (void)setNeedsUpdateConfiguration;
- (void)updateConfiguration;
@property (nonatomic, copy) UIButtonConfigurationUpdateHandler configurationUpdateHandler;
@property (nonatomic) BOOL automaticallyUpdatesConfiguration;
@property (nonatomic) UIEdgeInsets contentEdgeInsets, titleEdgeInsets, imageEdgeInsets;
@property (nonatomic) BOOL reversesTitleShadowWhenHighlighted, adjustsImageWhenHighlighted, adjustsImageWhenDisabled;
@property (nonatomic) BOOL showsTouchWhenHighlighted;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic) NSLineBreakMode lineBreakMode;
@property (nonatomic) CGSize titleShadowOffset;
@property (nonatomic, strong) UIColor *tintColor;
@property (nonatomic) UIButtonRole role;
@property (nonatomic, readonly) UIButtonType buttonType;
@property (nonatomic, copy) UIMenu *menu;
@property (nonatomic) BOOL showsMenuAsPrimaryAction;
@property (nonatomic) BOOL changesSelectionAsPrimaryAction;
@property (nonatomic, getter=isPointerInteractionEnabled) BOOL pointerInteractionEnabled;
- (void)setTitle:(NSString *)title forState:(UIControlState)state;
- (void)setTitleColor:(UIColor *)color forState:(UIControlState)state;
- (void)setTitleShadowColor:(UIColor *)color forState:(UIControlState)state;
- (void)setImage:(UIImage *)image forState:(UIControlState)state;
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state;
- (void)setPreferredSymbolConfiguration:(UIImageSymbolConfiguration *)configuration forImageInState:(UIControlState)state;
- (void)setAttributedTitle:(NSAttributedString *)title forState:(UIControlState)state;
- (NSString *)titleForState:(UIControlState)state;
- (UIColor *)titleColorForState:(UIControlState)state;
- (UIColor *)titleShadowColorForState:(UIControlState)state;
- (UIImage *)imageForState:(UIControlState)state;
- (UIImage *)backgroundImageForState:(UIControlState)state;
- (NSAttributedString *)attributedTitleForState:(UIControlState)state;
@property (nonatomic, readonly, strong) NSString *currentTitle;
@property (nonatomic, readonly, strong) UIColor *currentTitleColor, *currentTitleShadowColor;
@property (nonatomic, readonly, strong) UIImage *currentImage, *currentBackgroundImage;
@property (nonatomic, readonly, strong) NSAttributedString *currentAttributedTitle;
@property (nonatomic, readonly, strong) UILabel *titleLabel;
@property (nonatomic, readonly, strong) UIImageView *imageView;
@property (nonatomic, readonly, strong) UILabel *subtitleLabel;
- (CGRect)backgroundRectForBounds:(CGRect)bounds;
- (CGRect)contentRectForBounds:(CGRect)bounds;
- (CGRect)titleRectForContentRect:(CGRect)contentRect;
- (CGRect)imageRectForContentRect:(CGRect)contentRect;
@end
#endif
