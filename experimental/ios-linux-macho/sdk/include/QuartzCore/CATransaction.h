#ifndef CATRANSACTION_H
#define CATRANSACTION_H
#import <Foundation/Foundation.h>
#include <QuartzCore/CABase.h>
@class CAMediaTimingFunction;
@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void)flush;
+ (void)lock;
+ (void)unlock;
+ (CFTimeInterval)animationDuration;
+ (void)setAnimationDuration:(CFTimeInterval)dur;
+ (CAMediaTimingFunction *)animationTimingFunction;
+ (void)setAnimationTimingFunction:(CAMediaTimingFunction *)function;
+ (BOOL)disableActions;
+ (void)setDisableActions:(BOOL)flag;
+ (void (^)(void))completionBlock;
+ (void)setCompletionBlock:(void (^)(void))block;
+ (id)valueForKey:(NSString *)key;
+ (void)setValue:(id)anObject forKey:(NSString *)key;
@end
CA_EXTERN NSString *const kCATransactionAnimationDuration, *const kCATransactionDisableActions,
    *const kCATransactionAnimationTimingFunction, *const kCATransactionCompletionBlock;
#endif
