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
// What key-value coding finds as a text's "textInputTraits": apps give the caret a colour of its own through it, or none.
@interface UITextInputTraits : NSObject
@property(nonatomic, strong) UIColor *insertionPointColor;
@end
