#import <UIKit/UIImage.h>
#import <UIKit/UIGraphics.h>
#ifdef __cplusplus
extern "C" {
#endif
CGFloat ApxScreenScale(void);
// A bitmap context in UIKit's coordinates (points, y down), not made current. NULL for an empty or huge size.
CGContextRef ApxCreateImageContext(CGSize size, BOOL opaque, CGFloat scale);
// Draws an SF Symbol's stand-in, filling rect, in the current fill colour. NO when the name has no drawing.
BOOL ApxDrawSymbol(CGContextRef c, NSString *name, CGRect rect, CGFloat lineWidth, UIColor *color);
// Width over height of the drawing; 0 for an unknown name.
CGFloat ApxSymbolAspect(NSString *name);
#ifdef __cplusplus
}
#endif
