#ifndef CASCROLLLAYER_H
#define CASCROLLLAYER_H
#import <QuartzCore/CALayer.h>
typedef NSString *CAScrollLayerScrollMode NS_TYPED_ENUM;
@interface CAScrollLayer : CALayer
- (void)scrollToPoint:(CGPoint)p;
- (void)scrollToRect:(CGRect)r;
@property(copy) CAScrollLayerScrollMode scrollMode;
@end
CA_EXTERN CAScrollLayerScrollMode const kCAScrollNone, kCAScrollVertically, kCAScrollHorizontally, kCAScrollBoth;
#endif
