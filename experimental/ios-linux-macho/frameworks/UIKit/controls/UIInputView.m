// Views in the keyboard's place or above it. TextEditing.m places them.
#import <UIKit/UIKit.h>
#import "../layout/UIKitBridge_Private.h"

@implementation UIInputView
- (instancetype)initWithFrame:(CGRect)frame inputViewStyle:(UIInputViewStyle)style {
  if ((self = [super initWithFrame:frame])) {
    _inputViewStyle = style;
    if (style == UIInputViewStyleKeyboard)
      self.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        return t.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithWhite:0.17 alpha:1]
                                                                : [UIColor colorWithRed:0.82 green:0.835 blue:0.86 alpha:1];
      }];
  }
  return self;
}
- (instancetype)initWithFrame:(CGRect)frame { return [self initWithFrame:frame inputViewStyle:UIInputViewStyleDefault]; }
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) _inputViewStyle = [c decodeIntegerForKey:@"UIInputViewStyle"];
  return self;
}
- (void)setAllowsSelfSizing:(BOOL)allows {
  _allowsSelfSizing = allows;
  apx_input_view_changed(self);
}
@end

@implementation UIInputViewController
- (void)loadView {
  if (self.nibName) [super loadView];
  else self.view = [[UIInputView alloc] initWithFrame:CGRectZero inputViewStyle:UIInputViewStyleKeyboard];
}
- (UIInputView *)inputView {
  UIView *v = self.view;
  return [v isKindOfClass:[UIInputView class]] ? (UIInputView *)v : nil;
}
- (void)setInputView:(UIInputView *)view { self.view = view; }
- (BOOL)hasFullAccess { return NO; }  // these two are for keyboards in extensions
- (BOOL)needsInputModeSwitchKey { return NO; }
- (void)dismissKeyboard { [UIApplication.sharedApplication sendAction:@selector(resignFirstResponder) to:nil from:self forEvent:nil]; }
@end
