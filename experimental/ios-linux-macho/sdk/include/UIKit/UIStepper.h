#ifndef APX_UISTEPPER_H
#define APX_UISTEPPER_H
#import <UIKit/UIControl.h>
#import <UIKit/UIImage.h>
@interface UIStepper : UIControl
@property (nonatomic, getter=isContinuous) BOOL continuous;
@property (nonatomic) BOOL autorepeat, wraps;
@property (nonatomic) double value, minimumValue, maximumValue, stepValue;
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state;
- (UIImage *)backgroundImageForState:(UIControlState)state;
- (void)setIncrementImage:(UIImage *)image forState:(UIControlState)state;
- (UIImage *)incrementImageForState:(UIControlState)state;
- (void)setDecrementImage:(UIImage *)image forState:(UIControlState)state;
- (UIImage *)decrementImageForState:(UIControlState)state;
@end
#endif
