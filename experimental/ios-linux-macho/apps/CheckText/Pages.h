#import <UIKit/UIKit.h>
// The callbacks since the page was opened or the label was tapped, "a | b | c".
void event(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
@interface CTPagesController : UIViewController
@property (nonatomic, readonly) UIView *page;  // where a page puts its views
@end
@interface CTPagesController (Text)
- (void)showEditor;
- (void)showComposer;
- (void)showLinks;
@end
@interface CTPagesController (Pickers)
- (void)showFruit;
- (void)showWheels;
- (void)showCompact;
- (void)showInline;
@end
@interface CTPagesController (Alerts)
- (void)showOld;
@end
