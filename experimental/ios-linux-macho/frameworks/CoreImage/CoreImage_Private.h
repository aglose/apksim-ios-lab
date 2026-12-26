#import <CoreImage/CoreImage.h>
#import "Foundation/Foundation_Private.h"

typedef float F4 __attribute__((ext_vector_type(4)));  // r g b a, premultiplied, linear sRGB (the working space)
typedef struct { long x, y, w, h; } Tile;              // rows go up from y
typedef void (^Fill)(F4 *out, Tile t);

@interface CIImage ()
// Something that fills any tile; it need not care for what is outside the extent.
+ (instancetype)_apxWithExtent:(CGRect)extent fill:(Fill)fill;
- (CIImage *)_apxSharp;  // itself; when a transform makes it larger, the pixels stay squares
// Transparent outside the extent.
- (void)_apxFill:(F4 *)out tile:(Tile)t;
@end

float apx_ci_linear(float v);   // from sRGB
float apx_ci_encoded(float v);  // to it
F4 apx_ci_color(CIColor *c);    // premultiplied, linear
CIImage *apx_ci_blur(CIImage *image, double sigma, BOOL box);
// c = f(color), on colors that are not premultiplied.
CIImage *apx_ci_map(CIImage *image, F4 (^f)(F4 color));
CIImage *apx_ci_combine(CIImage *front, CIImage *back, F4 (^f)(F4 front, F4 back));
