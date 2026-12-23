#import <UIKit/UIFont.h>
#import "CoreGraphics/ApxFonts.h"
@interface UIFont (Apx)
+ (UIFont *)_apxFontWithFace:(ApxFontFace *)face size:(CGFloat)size;
@property(nonatomic, readonly) ApxFontFace *_apxFace;
@end
