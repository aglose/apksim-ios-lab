#ifndef APX_UIMENUCONTROLLER_H
#define APX_UIMENUCONTROLLER_H
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIKitDefines.h>
@class UIMenuItem, UIView;
typedef NS_ENUM(NSInteger, UIMenuControllerArrowDirection) {
  UIMenuControllerArrowDefault, UIMenuControllerArrowUp, UIMenuControllerArrowDown, UIMenuControllerArrowLeft,
  UIMenuControllerArrowRight,
};
// The edit menu: what the first responder can do of the standard edit actions, then the app's own items.
@interface UIMenuController : NSObject
@property (class, nonatomic, readonly) UIMenuController *sharedMenuController;
@property (nonatomic, getter=isMenuVisible) BOOL menuVisible;
@property (nonatomic) UIMenuControllerArrowDirection arrowDirection;
@property (nonatomic, copy) NSArray<UIMenuItem *> *menuItems;
@property (nonatomic, readonly) CGRect menuFrame;  // on the screen; CGRectZero while it is hidden
- (void)setMenuVisible:(BOOL)menuVisible animated:(BOOL)animated;
- (void)setTargetRect:(CGRect)targetRect inView:(UIView *)targetView;
- (void)showMenuFromView:(UIView *)targetView rect:(CGRect)targetRect;
- (void)hideMenuFromView:(UIView *)targetView;
- (void)hideMenu;
- (void)update;
@end
@interface UIMenuItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic) SEL action;
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action NS_DESIGNATED_INITIALIZER;
@end
UIKIT_EXTERN NSNotificationName const UIMenuControllerWillShowMenuNotification, UIMenuControllerDidShowMenuNotification,
    UIMenuControllerWillHideMenuNotification, UIMenuControllerDidHideMenuNotification,
    UIMenuControllerMenuFrameDidChangeNotification;
#endif
