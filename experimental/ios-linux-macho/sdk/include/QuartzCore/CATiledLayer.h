#ifndef CATILEDLAYER_H
#define CATILEDLAYER_H
#import <QuartzCore/CALayer.h>
@interface CATiledLayer : CALayer
+ (CFTimeInterval)fadeDuration;
@property size_t levelsOfDetail, levelsOfDetailBias;
@property CGSize tileSize;
@end
#endif
