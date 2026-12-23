#ifndef APX_UIMENUCONTROLLER_H
#define APX_UIMENUCONTROLLER_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIMenuItem, UIView;
typedef NS_ENUM(NSInteger, UIMenuControllerArrowDirection) {
  UIMenuControllerArrowDefault, UIMenuControllerArrowUp, UIMenuControllerArrowDown, UIMenuControllerArrowLeft, UIMenuControllerArrowRight
};
@interface UIMenuController : NSObject
@property(class, nonatomic, readonly) UIMenuController *sharedMenuController;
@property(nonatomic, getter=isMenuVisible) BOOL menuVisible;
- (void)setMenuVisible:(BOOL)menuVisible animated:(BOOL)animated;
- (void)setTargetRect:(CGRect)targetRect inView:(UIView *)targetView;
- (void)showMenuFromView:(UIView *)targetView rect:(CGRect)targetRect;
- (void)hideMenuFromView:(UIView *)targetView;
- (void)hideMenu;
@property(nonatomic) UIMenuControllerArrowDirection arrowDirection;
@property(nonatomic, copy) NSArray<UIMenuItem *> *menuItems;
- (void)update;
@property(nonatomic, readonly) CGRect menuFrame;
@end
@interface UIMenuItem : NSObject
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action NS_DESIGNATED_INITIALIZER;
@property(nonatomic, copy) NSString *title;
@property(nonatomic) SEL action;
@end
UIKIT_EXTERN NSNotificationName const UIMenuControllerWillShowMenuNotification, UIMenuControllerDidShowMenuNotification,
    UIMenuControllerWillHideMenuNotification, UIMenuControllerDidHideMenuNotification, UIMenuControllerMenuFrameDidChangeNotification;
#endif
