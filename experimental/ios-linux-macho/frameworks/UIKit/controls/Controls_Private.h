// Shared by controls/ and vc/.
#import "Layout_Private.h"
#import "ApxTextLayout.h"
#import "apx.h"

// Rounded up to whole pixels, as UIKit's content sizes are.
double apx_ceil(double points);
CGSize apx_ceil_size(CGSize size);
// The rectangle for content of a size in bounds, as a content mode places it.
CGRect apx_content_rect(CGSize content, CGRect bounds, UIViewContentMode mode);
// NSTextAlignmentNatural and leading/trailing resolved for a view.
BOOL apx_right_to_left(UIView *view);
// An image of a symbol by name for the controls' own marks (checkmark, chevron...), drawn as strokes in a square of the
// given size; a template image. Independent of what +[UIImage systemImageNamed:] knows.
typedef NS_ENUM(NSInteger, ApxGlyph) {
  ApxGlyphChevronBack,
  ApxGlyphChevronForward,
  ApxGlyphChevronUp,
  ApxGlyphChevronDown,
  ApxGlyphCheck,
  ApxGlyphClear,
  ApxGlyphSearch,
  ApxGlyphPlus,
  ApxGlyphMinus,
  ApxGlyphInfo,
  ApxGlyphReorder,
  ApxGlyphClose,
  ApxGlyphMore,
};
UIImage *apx_glyph(ApxGlyph glyph, CGFloat size);

@interface UIView (ApxControls)
// Applies the UIAppearance proxies once, before the view first gets a window (UIAppearance.m).
- (void)_apxApplyAppearance;
@end
void apx_apply_appearance(UIView *view);

@interface UIAction (ApxPerform)
- (void)_apxPerformWithSender:(id)sender;
@end

// Text editing shared by UITextField, UITextView (TextEditing.m).
@interface ApxTextPosition : UITextPosition
@property(nonatomic) NSUInteger index;
+ (instancetype)at:(NSUInteger)index;
@end
@interface ApxTextRange : UITextRange
@property(nonatomic) NSRange range;
+ (instancetype)range:(NSRange)range;
@end
@protocol ApxTextEditor <NSObject>
// The keyboard's keys, with delegate callbacks: text is one composed character, "\n" is return, "\b" is delete.
- (void)_apxKey:(NSString *)text;
@end
// How much of the bottom of a window the keyboard (or an inputView with its accessory) covers now, in points.
CGFloat apx_keyboard_height(UIWindow *window);
