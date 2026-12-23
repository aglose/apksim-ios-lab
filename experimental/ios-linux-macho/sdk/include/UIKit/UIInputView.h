#ifndef APX_UIINPUTVIEW_H
#define APX_UIINPUTVIEW_H
#import <UIKit/UIView.h>
#import <UIKit/UIViewController.h>
typedef NS_ENUM(NSInteger, UIInputViewStyle) {
  UIInputViewStyleDefault,
  UIInputViewStyleKeyboard,  // the background of the keyboard
};
@interface UIInputView : UIView
- (instancetype)initWithFrame:(CGRect)frame inputViewStyle:(UIInputViewStyle)inputViewStyle;
@property (nonatomic, readonly) UIInputViewStyle inputViewStyle;
@property (nonatomic) BOOL allowsSelfSizing;  // as high as its constraints say
@end
@interface UIInputViewController : UIViewController
@property (nonatomic, strong) UIInputView *inputView;  // the controller's view
@property (nonatomic, copy) NSString *primaryLanguage;
@property (nonatomic) BOOL hasDictationKey;
@property (nonatomic, readonly) BOOL hasFullAccess, needsInputModeSwitchKey;
- (void)dismissKeyboard;
@end
#endif
