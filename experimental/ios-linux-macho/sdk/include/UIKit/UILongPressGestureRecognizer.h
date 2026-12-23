#ifndef APX_UILONGPRESSGESTURERECOGNIZER_H
#define APX_UILONGPRESSGESTURERECOGNIZER_H
#import <UIKit/UIGestureRecognizer.h>
@interface UILongPressGestureRecognizer : UIGestureRecognizer
@property(nonatomic) NSUInteger numberOfTapsRequired;
@property(nonatomic) NSUInteger numberOfTouchesRequired;
@property(nonatomic) NSTimeInterval minimumPressDuration;
@property(nonatomic) CGFloat allowableMovement;
@end
#endif
