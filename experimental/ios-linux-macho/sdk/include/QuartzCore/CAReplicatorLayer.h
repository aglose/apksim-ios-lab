#ifndef CAREPLICATORLAYER_H
#define CAREPLICATORLAYER_H
#import <QuartzCore/CALayer.h>
@interface CAReplicatorLayer : CALayer
@property NSInteger instanceCount;
@property BOOL preservesDepth;
@property CFTimeInterval instanceDelay;
@property CATransform3D instanceTransform;
@property CGColorRef instanceColor;
@property float instanceRedOffset, instanceGreenOffset, instanceBlueOffset, instanceAlphaOffset;
@end
#endif
