#import "Controls_Private.h"
@interface ApxSelectionRect : UITextSelectionRect
+ (instancetype)rect:(CGRect)rect;
@end
// Implemented by UITextField and UITextView; called by apx_first_responder_changed.
@interface NSObject (ApxEditing)
- (void)_apxBeganEditing;
- (void)_apxEndedEditing;
- (void)_apxForceEnd;  // resigns whatever the delegate says
@end
void apx_reload_input_views(UIResponder *responder);
