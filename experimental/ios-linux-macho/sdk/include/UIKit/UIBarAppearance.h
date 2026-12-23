#ifndef APX_UIBARAPPEARANCE_H
#define APX_UIBARAPPEARANCE_H
#import <UIKit/UIBarItem.h>
#import <UIKit/UIColor.h>
@class UIBlurEffect;
@interface UIBarButtonItemStateAppearance : NSObject
@property (nonatomic, copy) NSDictionary<NSAttributedStringKey, id> *titleTextAttributes;
@property (nonatomic) UIOffset titlePositionAdjustment;
@property (nonatomic, strong) UIImage *backgroundImage;
@end
@interface UIBarButtonItemAppearance : NSObject <NSCopying>
- (instancetype)initWithStyle:(UIBarButtonItemStyle)style;
- (void)configureWithDefaultForStyle:(UIBarButtonItemStyle)style;
@property (nonatomic, readonly, strong) UIBarButtonItemStateAppearance *normal, *highlighted, *disabled, *focused;
@end
@interface UIBarAppearance : NSObject <NSCopying>
- (instancetype)initWithIdiom:(NSInteger)idiom;
- (instancetype)initWithBarAppearance:(UIBarAppearance *)barAppearance;
- (void)configureWithDefaultBackground;
- (void)configureWithOpaqueBackground;
- (void)configureWithTransparentBackground;
@property (nonatomic, copy) UIBlurEffect *backgroundEffect;
@property (nonatomic, copy) UIColor *backgroundColor;
@property (nonatomic, strong) UIImage *backgroundImage;
@property (nonatomic) UIViewContentMode backgroundImageContentMode;
@property (nonatomic, copy) UIColor *shadowColor;
@property (nonatomic, strong) UIImage *shadowImage;
@end
@interface UINavigationBarAppearance : UIBarAppearance
@property (nonatomic, copy) NSDictionary<NSAttributedStringKey, id> *titleTextAttributes, *largeTitleTextAttributes;
@property (nonatomic) UIOffset titlePositionAdjustment;
@property (nonatomic, copy) UIBarButtonItemAppearance *buttonAppearance, *doneButtonAppearance, *backButtonAppearance;
@property (nonatomic, readonly, strong) UIImage *backIndicatorImage, *backIndicatorTransitionMaskImage;
- (void)setBackIndicatorImage:(UIImage *)image transitionMaskImage:(UIImage *)mask;
@end
@interface UIToolbarAppearance : UIBarAppearance
@property (nonatomic, copy) UIBarButtonItemAppearance *buttonAppearance, *doneButtonAppearance;
@end
@interface UITabBarItemStateAppearance : NSObject
@property (nonatomic, copy) NSDictionary<NSAttributedStringKey, id> *titleTextAttributes, *badgeTextAttributes;
@property (nonatomic, copy) UIColor *iconColor, *badgeBackgroundColor;
@property (nonatomic) UIOffset titlePositionAdjustment, badgePositionAdjustment, badgeTitlePositionAdjustment;
@end
@interface UITabBarItemAppearance : NSObject <NSCopying>
- (instancetype)initWithStyle:(NSInteger)style;
@property (nonatomic, readonly, strong) UITabBarItemStateAppearance *normal, *selected, *disabled, *focused;
@end
@interface UITabBarAppearance : UIBarAppearance
@property (nonatomic, copy) UITabBarItemAppearance *stackedLayoutAppearance, *inlineLayoutAppearance, *compactInlineLayoutAppearance;
@property (nonatomic, copy) UIColor *selectionIndicatorTintColor;
@property (nonatomic, strong) UIImage *selectionIndicatorImage;
@end
#endif
