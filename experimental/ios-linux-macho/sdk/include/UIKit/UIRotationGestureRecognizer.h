#ifndef APX_UIROTATIONGESTURERECOGNIZER_H
#define APX_UIROTATIONGESTURERECOGNIZER_H
#import <UIKit/UIGestureRecognizer.h>
@interface UIRotationGestureRecognizer : UIGestureRecognizer
@property(nonatomic) CGFloat rotation;
@property(nonatomic, readonly) CGFloat velocity;
@end
#endif
