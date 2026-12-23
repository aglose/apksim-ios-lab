#ifndef APX_UITABBAR_H
#define APX_UITABBAR_H
#import <UIKit/UIBarAppearance.h>
#import <UIKit/UIView.h>
@class UITabBar;
typedef NS_ENUM(NSInteger, UITabBarItemPositioning) {
  UITabBarItemPositioningAutomatic, UITabBarItemPositioningFill, UITabBarItemPositioningCentered,
};
@protocol UITabBarDelegate <NSObject>
@optional
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item;
@end
@interface UITabBar : UIView
@property (nonatomic, weak) id<UITabBarDelegate> delegate;
@property (nonatomic, copy) NSArray<UITabBarItem *> *items;
@property (nonatomic, weak) UITabBarItem *selectedItem;
- (void)setItems:(NSArray<UITabBarItem *> *)items animated:(BOOL)animated;
@property (nonatomic, strong) UIColor *tintColor, *barTintColor, *unselectedItemTintColor, *selectedImageTintColor;
@property (nonatomic, strong) UIImage *backgroundImage, *selectionIndicatorImage, *shadowImage;
@property (nonatomic) UITabBarItemPositioning itemPositioning;
@property (nonatomic) CGFloat itemWidth, itemSpacing;
@property (nonatomic) UIBarStyle barStyle;
@property (nonatomic, getter=isTranslucent) BOOL translucent;
@property (nonatomic, copy) UITabBarAppearance *standardAppearance, *scrollEdgeAppearance;
@end
#endif
