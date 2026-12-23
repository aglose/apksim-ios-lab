#ifndef APX_UITAPGESTURERECOGNIZER_H
#define APX_UITAPGESTURERECOGNIZER_H
#import <UIKit/UIGestureRecognizer.h>
@interface UITapGestureRecognizer : UIGestureRecognizer
@property(nonatomic) NSUInteger numberOfTapsRequired;
@property(nonatomic) NSUInteger numberOfTouchesRequired;
@property(nonatomic) UIEventButtonMask buttonMaskRequired;
@end
#endif
