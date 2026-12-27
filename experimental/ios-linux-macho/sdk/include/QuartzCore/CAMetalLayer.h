// The layer that Metal draws into.
#ifndef CAMETALLAYER_H
#define CAMETALLAYER_H
#import <Metal/Metal.h>
#import <QuartzCore/CALayer.h>
NS_ASSUME_NONNULL_BEGIN
@class CAMetalLayer;
@protocol CAMetalDrawable <MTLDrawable>
@property(readonly) id<MTLTexture> texture;
@property(readonly) CAMetalLayer *layer;
@end
@interface CAMetalLayer : CALayer
@property(strong, nullable) id<MTLDevice> device;
@property(readonly, nullable) id<MTLDevice> preferredDevice;
@property MTLPixelFormat pixelFormat;
@property BOOL framebufferOnly;
@property CGSize drawableSize;
@property NSUInteger maximumDrawableCount;
@property BOOL presentsWithTransaction;
@property(nullable) CGColorSpaceRef colorspace;
@property BOOL allowsNextDrawableTimeout;
@property BOOL wantsExtendedDynamicRangeContent;
@property(copy, nullable) NSDictionary *developerHUDProperties;
- (nullable id<CAMetalDrawable>)nextDrawable;
@end
NS_ASSUME_NONNULL_END
#endif
