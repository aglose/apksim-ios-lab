#ifndef APX_UIPINCHGESTURERECOGNIZER_H
#define APX_UIPINCHGESTURERECOGNIZER_H
#import <UIKit/UIGestureRecognizer.h>
@interface UIPinchGestureRecognizer : UIGestureRecognizer
@property(nonatomic) CGFloat scale;
@property(nonatomic, readonly) CGFloat velocity;
@end
#endif
