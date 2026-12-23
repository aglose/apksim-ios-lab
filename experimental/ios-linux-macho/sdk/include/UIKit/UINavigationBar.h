#ifndef APX_UINAVIGATIONBAR_H
#define APX_UINAVIGATIONBAR_H
#import <UIKit/UIBarAppearance.h>
#import <UIKit/UIView.h>
@class UINavigationItem, UINavigationBar, UISearchController;
@protocol UINavigationBarDelegate <UIBarPositioningDelegate>
@optional
- (BOOL)navigationBar:(UINavigationBar *)navigationBar shouldPushItem:(UINavigationItem *)item;
- (void)navigationBar:(UINavigationBar *)navigationBar didPushItem:(UINavigationItem *)item;
- (BOOL)navigationBar:(UINavigationBar *)navigationBar shouldPopItem:(UINavigationItem *)item;
- (void)navigationBar:(UINavigationBar *)navigationBar didPopItem:(UINavigationItem *)item;
@end
@interface UINavigationBar : UIView <NSCoding, UIBarPositioning>
@property (nonatomic) UIBarStyle barStyle;
@property (nonatomic, weak) id<UINavigationBarDelegate> delegate;
@property (nonatomic, getter=isTranslucent) BOOL translucent;
- (void)pushNavigationItem:(UINavigationItem *)item animated:(BOOL)animated;
- (UINavigationItem *)popNavigationItemAnimated:(BOOL)animated;
@property (nonatomic, readonly, strong) UINavigationItem *topItem, *backItem;
@property (nonatomic, copy) NSArray<UINavigationItem *> *items;
- (void)setItems:(NSArray<UINavigationItem *> *)items animated:(BOOL)animated;
@property (nonatomic) BOOL prefersLargeTitles;
@property (nonatomic, strong) UIColor *tintColor;
@property (nonatomic, strong) UIColor *barTintColor;
- (void)setBackgroundImage:(UIImage *)image forBarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backgroundImageForBarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)barMetrics;
- (void)setBackgroundImage:(UIImage *)image forBarMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backgroundImageForBarMetrics:(UIBarMetrics)barMetrics;
@property (nonatomic, strong) UIImage *shadowImage;
@property (nonatomic, copy) NSDictionary<NSAttributedStringKey, id> *titleTextAttributes, *largeTitleTextAttributes;
- (CGFloat)titleVerticalPositionAdjustmentForBarMetrics:(UIBarMetrics)barMetrics;
- (void)setTitleVerticalPositionAdjustment:(CGFloat)adjustment forBarMetrics:(UIBarMetrics)barMetrics;
@property (nonatomic, strong) UIImage *backIndicatorImage, *backIndicatorTransitionMaskImage;
@property (nonatomic, copy) UINavigationBarAppearance *standardAppearance, *compactAppearance, *scrollEdgeAppearance,
    *compactScrollEdgeAppearance;
@end
typedef NS_ENUM(NSInteger, UINavigationItemLargeTitleDisplayMode) {
  UINavigationItemLargeTitleDisplayModeAutomatic, UINavigationItemLargeTitleDisplayModeAlways,
  UINavigationItemLargeTitleDisplayModeNever,
};
typedef NS_ENUM(NSInteger, UINavigationItemBackButtonDisplayMode) {
  UINavigationItemBackButtonDisplayModeDefault, UINavigationItemBackButtonDisplayModeGeneric,
  UINavigationItemBackButtonDisplayModeMinimal,
};
@interface UINavigationItem : NSObject <NSCoding>
- (instancetype)initWithTitle:(NSString *)title;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIView *titleView;
@property (nonatomic, copy) NSString *prompt;
@property (nonatomic, strong) UIBarButtonItem *backBarButtonItem;
@property (nonatomic, copy) NSString *backButtonTitle;
@property (nonatomic, copy) UIAction *backAction;
@property (nonatomic) BOOL hidesBackButton;
- (void)setHidesBackButton:(BOOL)hidesBackButton animated:(BOOL)animated;
@property (nonatomic) UINavigationItemBackButtonDisplayMode backButtonDisplayMode;
@property (nonatomic, copy) NSArray<UIBarButtonItem *> *leftBarButtonItems, *rightBarButtonItems;
- (void)setLeftBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated;
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated;
@property (nonatomic) BOOL leftItemsSupplementBackButton;
@property (nonatomic, strong) UIBarButtonItem *leftBarButtonItem, *rightBarButtonItem;
- (void)setLeftBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated;
- (void)setRightBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated;
@property (nonatomic) UINavigationItemLargeTitleDisplayMode largeTitleDisplayMode;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic) BOOL hidesSearchBarWhenScrolling;
@property (nonatomic, copy) UINavigationBarAppearance *standardAppearance, *compactAppearance, *scrollEdgeAppearance,
    *compactScrollEdgeAppearance;
@end
#endif
