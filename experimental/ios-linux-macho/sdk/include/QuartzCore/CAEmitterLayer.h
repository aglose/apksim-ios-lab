#ifndef CAEMITTERLAYER_H
#define CAEMITTERLAYER_H
#import <QuartzCore/CALayer.h>
typedef NSString *CAEmitterLayerEmitterShape NS_TYPED_ENUM;
typedef NSString *CAEmitterLayerEmitterMode NS_TYPED_ENUM;
typedef NSString *CAEmitterLayerRenderMode NS_TYPED_ENUM;
@interface CAEmitterCell : NSObject <NSSecureCoding, CAMediaTiming>
+ (instancetype)emitterCell;
@property(copy) NSString *name;
@property(getter=isEnabled) BOOL enabled;
@property float birthRate, lifetime, lifetimeRange;
@property CGFloat emissionLatitude, emissionLongitude, emissionRange, velocity, velocityRange;
@property CGFloat xAcceleration, yAcceleration, zAcceleration;
@property CGFloat scale, scaleRange, scaleSpeed, spin, spinRange;
@property CGColorRef color;
@property float redRange, greenRange, blueRange, alphaRange, redSpeed, greenSpeed, blueSpeed, alphaSpeed;
@property(strong) id contents;
@property CGRect contentsRect;
@property CGFloat contentsScale;
@property(copy) NSArray<CAEmitterCell *> *emitterCells;
@end
@interface CAEmitterLayer : CALayer
@property(copy) NSArray<CAEmitterCell *> *emitterCells;
@property float birthRate, lifetime;
@property CGPoint emitterPosition;
@property CGFloat emitterZPosition;
@property CGSize emitterSize;
@property CGFloat emitterDepth;
@property(copy) CAEmitterLayerEmitterShape emitterShape;
@property(copy) CAEmitterLayerEmitterMode emitterMode;
@property(copy) CAEmitterLayerRenderMode renderMode;
@property BOOL preservesDepth;
@property float velocity, scale, spin;
@property unsigned int seed;
@end
CA_EXTERN CAEmitterLayerEmitterShape const kCAEmitterLayerPoint, kCAEmitterLayerLine, kCAEmitterLayerRectangle,
    kCAEmitterLayerCuboid, kCAEmitterLayerCircle, kCAEmitterLayerSphere;
CA_EXTERN CAEmitterLayerEmitterMode const kCAEmitterLayerPoints, kCAEmitterLayerOutline, kCAEmitterLayerSurface,
    kCAEmitterLayerVolume;
CA_EXTERN CAEmitterLayerRenderMode const kCAEmitterLayerUnordered, kCAEmitterLayerOldestFirst, kCAEmitterLayerOldestLast,
    kCAEmitterLayerBackToFront, kCAEmitterLayerAdditive;
#endif
