// What the rest of the kit calls: asset catalogs (Catalog.m), nibs (NibDecoder.m, UINib.m), storyboards (UIStoryboard.m).
#import <UIKit/UIKit.h>

// ---- Asset catalogs ----
// The image or colour of a bundle's Assets.car (nil: the main bundle). nil when there is no such name in it.
UIImage *apx_catalog_image(NSString *name, NSBundle *bundle, UITraitCollection *traits);
UIColor *apx_catalog_color(NSString *name, NSBundle *bundle, UITraitCollection *traits);
// A catalog image as it looks with other traits (dark variant); the image itself when it has no variants.
UIImage *apx_image_for_traits(UIImage *image, UITraitCollection *traits);

// ---- Nibs ----
// Fills in a view made by -[UIView initWithCoder:].
void apx_nib_decode_view(UIView *view, NSCoder *coder);
void apx_nib_decode_control(UIControl *control, NSCoder *coder);
void apx_nib_decode_scroll_view(UIScrollView *view, NSCoder *coder);
void apx_nib_decode_gesture(UIGestureRecognizer *gesture, NSCoder *coder);
void apx_nib_decode_text_traits(NSObject<UITextInputTraits> *input, NSCoder *coder);
void apx_nib_decode_controller(UIViewController *vc, NSCoder *coder);
// Makes a nib's constraint active on the view that holds it; not when one of its items is outside that view.
void apx_nib_install(NSLayoutConstraint *constraint, UIView *view);
