#import <UIKit/UIGraphics.h>
#import <UIKit/UIImage.h>
@interface UIImage (Apx)
@property(nonatomic, readonly) CGImageRef _apxPixels;  // CGImage, or the CIImage drawn
// What UIImageView, buttons and bars show: the pixels to put in a layer. Template images (and symbols) come in the tint
// colour; the result for the last tint is kept, so this is cheap to call again. Not turned by imageOrientation.
- (CGImageRef)_apxCGImageWithTint:(UIColor *)tint;
@property(nonatomic, readonly) BOOL _apxIsTemplate;  // drawn in the tint colour: by its rendering mode, or a symbol
@end
#ifdef __cplusplus
extern "C" {
#endif
CGFloat ApxScreenScale(void);
// A bitmap context in UIKit's coordinates (points, y down), not made current. NULL for an empty or huge size.
CGContextRef ApxCreateImageContext(CGSize size, BOOL opaque, CGFloat scale);
// drawInRect:, with template images in tint (nil = black), in the current context.
void ApxDrawImage(UIImage *image, CGRect rect, UIColor *tint);
// The drawing for an SF Symbol, in black, into an empty bitmap context; a box with the start of the name when there is
// none. weight 100...900.
void ApxDrawSymbol(CGContextRef c, NSString *name, CGRect rect, int weight);
// Width over height of the drawing; 0 when there is none for the name.
CGFloat ApxSymbolAspect(NSString *name);
#ifdef __cplusplus
}
#endif
