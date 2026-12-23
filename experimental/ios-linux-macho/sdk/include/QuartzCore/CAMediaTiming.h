#ifndef CAMEDIATIMING_H
#define CAMEDIATIMING_H
#import <Foundation/Foundation.h>
#include <QuartzCore/CABase.h>
typedef NSString *CAMediaTimingFillMode NS_TYPED_ENUM;
@protocol CAMediaTiming
@property CFTimeInterval beginTime;
@property CFTimeInterval duration;
@property float speed;
@property CFTimeInterval timeOffset;
@property float repeatCount;
@property CFTimeInterval repeatDuration;
@property BOOL autoreverses;
@property(copy) CAMediaTimingFillMode fillMode;
@end
CA_EXTERN CAMediaTimingFillMode const kCAFillModeForwards, kCAFillModeBackwards, kCAFillModeBoth, kCAFillModeRemoved;
#endif
