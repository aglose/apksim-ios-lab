#ifndef CAANIMATION_H
#define CAANIMATION_H
#import <Foundation/Foundation.h>
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAMediaTimingFunction.h>
@class CAAnimation;
@protocol CAAnimationDelegate <NSObject>
@optional
- (void)animationDidStart:(CAAnimation *)anim;
- (void)animationDidStop:(CAAnimation *)anim finished:(BOOL)flag;
@end
typedef NSString *CAAnimationCalculationMode NS_TYPED_ENUM;
typedef NSString *CAAnimationRotationMode NS_TYPED_ENUM;
typedef NSString *CATransitionType NS_TYPED_ENUM;
typedef NSString *CATransitionSubtype NS_TYPED_ENUM;
typedef NSString *CAValueFunctionName NS_TYPED_ENUM;
typedef struct CAFrameRateRange { float minimum, maximum, preferred; } CAFrameRateRange;
CA_EXTERN const CAFrameRateRange CAFrameRateRangeDefault;
CA_EXTERN CAFrameRateRange CAFrameRateRangeMake(float minimum, float maximum, float preferred);
CA_EXTERN BOOL CAFrameRateRangeIsEqualToRange(CAFrameRateRange range, CAFrameRateRange other);

@interface CAAnimation : NSObject <NSSecureCoding, NSCopying, CAMediaTiming, CAAction>
+ (instancetype)animation;
+ (id)defaultValueForKey:(NSString *)key;
- (BOOL)shouldArchiveValueForKey:(NSString *)key;
@property(strong) CAMediaTimingFunction *timingFunction;
@property(strong) id<CAAnimationDelegate> delegate;
@property(getter=isRemovedOnCompletion) BOOL removedOnCompletion;
@property CAFrameRateRange preferredFrameRateRange;
@end

@interface CAValueFunction : NSObject <NSSecureCoding>
+ (instancetype)functionWithName:(CAValueFunctionName)name;
@property(readonly) CAValueFunctionName name;
@end

@interface CAPropertyAnimation : CAAnimation
+ (instancetype)animationWithKeyPath:(NSString *)path;
@property(copy) NSString *keyPath;
@property(getter=isAdditive) BOOL additive;
@property(getter=isCumulative) BOOL cumulative;
@property(strong) CAValueFunction *valueFunction;
@end

@interface CABasicAnimation : CAPropertyAnimation
@property(strong) id fromValue;
@property(strong) id toValue;
@property(strong) id byValue;
@end

@interface CAKeyframeAnimation : CAPropertyAnimation
@property(copy) NSArray *values;
@property CGPathRef path;
@property(copy) NSArray<NSNumber *> *keyTimes;
@property(copy) NSArray<CAMediaTimingFunction *> *timingFunctions;
@property(copy) CAAnimationCalculationMode calculationMode;
@property(copy) NSArray<NSNumber *> *tensionValues, *continuityValues, *biasValues;
@property(copy) CAAnimationRotationMode rotationMode;
@end

@interface CASpringAnimation : CABasicAnimation
@property CGFloat mass;
@property CGFloat stiffness;
@property CGFloat damping;
@property CGFloat initialVelocity;
@property(readonly) CFTimeInterval settlingDuration;
@property BOOL allowsOverdamping;
- (instancetype)initWithPerceptualDuration:(CFTimeInterval)perceptualDuration bounce:(CGFloat)bounce;
@property(readonly) CFTimeInterval perceptualDuration;
@property(readonly) CGFloat bounce;
@end

@interface CATransition : CAAnimation
@property(copy) CATransitionType type;
@property(copy) CATransitionSubtype subtype;
@property float startProgress;
@property float endProgress;
@end

@interface CAAnimationGroup : CAAnimation
@property(copy) NSArray<CAAnimation *> *animations;
@end

CA_EXTERN CAAnimationCalculationMode const kCAAnimationLinear, kCAAnimationDiscrete, kCAAnimationPaced,
    kCAAnimationCubic, kCAAnimationCubicPaced;
CA_EXTERN CAAnimationRotationMode const kCAAnimationRotateAuto, kCAAnimationRotateAutoReverse;
CA_EXTERN CATransitionType const kCATransitionFade, kCATransitionMoveIn, kCATransitionPush, kCATransitionReveal;
CA_EXTERN CATransitionSubtype const kCATransitionFromRight, kCATransitionFromLeft, kCATransitionFromTop,
    kCATransitionFromBottom;
CA_EXTERN CAValueFunctionName const kCAValueFunctionRotateX, kCAValueFunctionRotateY, kCAValueFunctionRotateZ,
    kCAValueFunctionScale, kCAValueFunctionScaleX, kCAValueFunctionScaleY, kCAValueFunctionScaleZ,
    kCAValueFunctionTranslate, kCAValueFunctionTranslateX, kCAValueFunctionTranslateY, kCAValueFunctionTranslateZ;
#endif
