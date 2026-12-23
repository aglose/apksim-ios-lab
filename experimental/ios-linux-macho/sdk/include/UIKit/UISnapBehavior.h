#ifndef APX_UISNAPBEHAVIOR_H
#define APX_UISNAPBEHAVIOR_H
#import <UIKit/UIDynamicBehavior.h>
@interface UISnapBehavior : UIDynamicBehavior
- (instancetype)initWithItem:(id<UIDynamicItem>)item snapToPoint:(CGPoint)point NS_DESIGNATED_INITIALIZER;
@property(nonatomic, assign) CGPoint snapPoint;
@property(nonatomic, assign) CGFloat damping;
@end
#endif
