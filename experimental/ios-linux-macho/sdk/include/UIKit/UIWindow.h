#ifndef APX_UIWINDOW_H
#define APX_UIWINDOW_H
#import <UIKit/UIView.h>
@class UIViewController, UIWindowScene;
typedef CGFloat UIWindowLevel NS_TYPED_EXTENSIBLE_ENUM;
@interface UIWindow : UIView
- (instancetype)initWithWindowScene:(UIWindowScene *)windowScene;
@property(nonatomic, weak) UIWindowScene *windowScene;
@property(nonatomic) BOOL canResizeToFitContent;
@property(nonatomic, strong) UIScreen *screen;
@property(nonatomic) UIWindowLevel windowLevel;
@property(nonatomic, readonly, getter=isKeyWindow) BOOL keyWindow;
@property(nonatomic, readonly) BOOL canBecomeKeyWindow;
- (void)becomeKeyWindow;
- (void)resignKeyWindow;
- (void)makeKeyWindow;
- (void)makeKeyAndVisible;
@property(nonatomic, strong) UIViewController *rootViewController;
- (void)sendEvent:(UIEvent *)event;
- (CGPoint)convertPoint:(CGPoint)point toWindow:(UIWindow *)window;
- (CGPoint)convertPoint:(CGPoint)point fromWindow:(UIWindow *)window;
- (CGRect)convertRect:(CGRect)rect toWindow:(UIWindow *)window;
- (CGRect)convertRect:(CGRect)rect fromWindow:(UIWindow *)window;
@end
UIKIT_EXTERN const UIWindowLevel UIWindowLevelNormal, UIWindowLevelAlert, UIWindowLevelStatusBar;
UIKIT_EXTERN NSNotificationName const UIWindowDidBecomeVisibleNotification, UIWindowDidBecomeHiddenNotification,
    UIWindowDidBecomeKeyNotification, UIWindowDidResignKeyNotification;
// Posted when a text input becomes or stops being the first responder.
UIKIT_EXTERN NSNotificationName const UIKeyboardWillShowNotification, UIKeyboardDidShowNotification,
    UIKeyboardWillHideNotification, UIKeyboardDidHideNotification, UIKeyboardWillChangeFrameNotification,
    UIKeyboardDidChangeFrameNotification;
UIKIT_EXTERN NSString *const UIKeyboardFrameBeginUserInfoKey, *const UIKeyboardFrameEndUserInfoKey,
    *const UIKeyboardAnimationDurationUserInfoKey, *const UIKeyboardAnimationCurveUserInfoKey,
    *const UIKeyboardIsLocalUserInfoKey;
// From before iOS 3.2, and still in the notifications.
UIKIT_EXTERN NSString *const UIKeyboardCenterBeginUserInfoKey, *const UIKeyboardCenterEndUserInfoKey, *const UIKeyboardBoundsUserInfoKey;
#endif
