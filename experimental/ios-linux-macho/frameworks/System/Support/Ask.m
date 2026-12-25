// A question of the system's that wants an answer in words: ApxSystemAlert with a text field. For App Intents.
#import "ApxSystem_Private.h"
#include "UIKitCore_Private.h"

// It has the keyboard while it asks, and the app's window gets it back.
@interface __APXAskWindow : ApxSystemWindow
@end
@implementation __APXAskWindow
- (BOOL)canBecomeKeyWindow { return !self.hidden; }
@end

// keyboard: a UIKeyboardType. `done` gets the text, or nil for Cancel, on the main thread.
void ApxSystemAsk(NSString *title, NSString *message, NSInteger keyboard, void (^done)(NSString *)) {
  ApxOnMain(^{
    __block ApxSystemWindow *window = [[__APXAskWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    window.rootViewController = [UIViewController new];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f) { f.keyboardType = (UIKeyboardType)keyboard; }];
    __weak UIAlertController *weak = alert;
    void (^end)(BOOL) = ^(BOOL yes) {
      NSString *text = yes ? weak.textFields.firstObject.text ?: @"" : nil;
      window.hidden = YES;
      window = nil;
      if (ApxAppState() == UIApplicationStateInactive) ApxAppForeground();
      done(text);
    };
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) { end(NO); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Done" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { end(YES); }]];
    ApxAppResignActive();
    window.hidden = NO;
    [window.rootViewController presentViewController:alert animated:YES completion:nil];
  });
}
