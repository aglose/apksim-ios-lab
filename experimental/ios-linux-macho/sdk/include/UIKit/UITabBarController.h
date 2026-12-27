#ifndef APX_UITABBARCONTROLLER_H
#define APX_UITABBARCONTROLLER_H
#import <UIKit/UIViewController.h>
#import <UIKit/UIViewControllerTransitioning.h>
#import <UIKit/UITabBar.h>
NS_ASSUME_NONNULL_BEGIN
@class UITabBarController;
NS_SWIFT_UI_ACTOR
@protocol UITabBarControllerDelegate <NSObject>
@optional
- (BOOL)tabBarController:(UITabBarController *)tabBarController shouldSelectViewController:(UIViewController *)viewController;
- (void)tabBarController:(UITabBarController *)tabBarController didSelectViewController:(UIViewController *)viewController;
- (UIInterfaceOrientationMask)tabBarControllerSupportedInterfaceOrientations:(UITabBarController *)tabBarController;
- (nullable id<UIViewControllerAnimatedTransitioning>)tabBarController:(UITabBarController *)tabBarController
    animationControllerForTransitionFromViewController:(UIViewController *)fromVC
                                      toViewController:(UIViewController *)toVC;
@end
NS_SWIFT_UI_ACTOR
@interface UITabBarController : UIViewController <UITabBarDelegate, NSCoding>
@property(nonatomic, copy, nullable) NSArray<__kindof UIViewController *> *viewControllers;
- (void)setViewControllers:(NSArray<__kindof UIViewController *> *_Nullable)viewControllers animated:(BOOL)animated;
@property(nonatomic, assign, nullable) __kindof UIViewController *selectedViewController;
@property (nonatomic) NSUInteger selectedIndex;
@property (nonatomic, readonly) UINavigationController *moreNavigationController;
@property(nonatomic, copy, nullable) NSArray<__kindof UIViewController *> *customizableViewControllers;
@property (nonatomic, readonly) UITabBar *tabBar;
@property (nonatomic, weak, nullable) id<UITabBarControllerDelegate> delegate;
@end
NS_ASSUME_NONNULL_END
#endif
