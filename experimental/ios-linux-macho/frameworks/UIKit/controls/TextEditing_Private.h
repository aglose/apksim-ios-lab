#import "Controls_Private.h"
@interface ApxSelectionRect : UITextSelectionRect
+ (instancetype)rect:(CGRect)rect;
@property(nonatomic) BOOL containsStart, containsEnd;
@end
// The edit menu (UIMenuController.m) for a rectangle of a view, and away with it. `other` may give one to show in place
// of what is suggested; nil keeps that.
void apx_show_edit_menu(UIView *view, CGRect rect, UIMenu * (^other)(NSArray<UIMenuElement *> *suggested));
void apx_hide_edit_menu(void);
// Implemented by UITextField and UITextView; called by apx_first_responder_changed.
@interface NSObject (ApxEditing)
- (void)_apxBeganEditing;
- (void)_apxEndedEditing;
- (void)_apxForceEnd;  // resigns whatever the delegate says
@end
void apx_reload_input_views(UIResponder *responder);
