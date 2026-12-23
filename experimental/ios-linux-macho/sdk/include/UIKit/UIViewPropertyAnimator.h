#ifndef APX_UIVIEWPROPERTYANIMATOR_H
#define APX_UIVIEWPROPERTYANIMATOR_H
#import <UIKit/UIView.h>
#import <UIKit/UIViewAnimating.h>
@interface UIViewPropertyAnimator : NSObject <UIViewImplicitlyAnimating>
@property(nonatomic, copy, readonly) id<UITimingCurveProvider> timingParameters;
@property(nonatomic, readonly) NSTimeInterval duration;
@property(nonatomic, readonly) NSTimeInterval delay;
@property(nonatomic, getter=isUserInteractionEnabled) BOOL userInteractionEnabled;
@property(nonatomic, getter=isManualHitTestingEnabled) BOOL manualHitTestingEnabled;
@property(nonatomic, getter=isInterruptible) BOOL interruptible;
@property(nonatomic) BOOL scrubsLinearly;
@property(nonatomic) BOOL pausesOnCompletion;
- (instancetype)initWithDuration:(NSTimeInterval)duration
                timingParameters:(id<UITimingCurveProvider>)parameters NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithDuration:(NSTimeInterval)duration
                           curve:(UIViewAnimationCurve)curve
                      animations:(void (^)(void))animations;
- (instancetype)initWithDuration:(NSTimeInterval)duration
                   controlPoint1:(CGPoint)point1
                   controlPoint2:(CGPoint)point2
                      animations:(void (^)(void))animations;
- (instancetype)initWithDuration:(NSTimeInterval)duration
                    dampingRatio:(CGFloat)ratio
                      animations:(void (^)(void))animations;
+ (instancetype)runningPropertyAnimatorWithDuration:(NSTimeInterval)duration
                                              delay:(NSTimeInterval)delay
                                            options:(UIViewAnimationOptions)options
                                         animations:(void (^)(void))animations
                                         completion:(void (^)(UIViewAnimatingPosition finalPosition))completion;
- (void)addAnimations:(void (^)(void))animation delayFactor:(CGFloat)delayFactor;
- (void)addAnimations:(void (^)(void))animation;
- (void)addCompletion:(void (^)(UIViewAnimatingPosition finalPosition))completion;
- (void)continueAnimationWithTimingParameters:(id<UITimingCurveProvider>)parameters
                               durationFactor:(CGFloat)durationFactor;
@end
#endif
