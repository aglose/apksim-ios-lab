// MetalKit from Apple's documentation, without its meshes, which are Model I/O's.
#ifndef METALKIT_H
#define METALKIT_H
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@class MTKView;
@protocol MTKViewDelegate <NSObject>
- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size NS_SWIFT_NAME(mtkView(_:drawableSizeWillChange:));
- (void)drawInMTKView:(MTKView *)view NS_SWIFT_NAME(draw(in:));
@end
@interface MTKView : UIView <NSCoding, CALayerDelegate>
- (instancetype)initWithFrame:(CGRect)frameRect device:(nullable id<MTLDevice>)device NS_DESIGNATED_INITIALIZER NS_SWIFT_NAME(init(frame:device:));
- (instancetype)initWithCoder:(NSCoder *)coder NS_DESIGNATED_INITIALIZER NS_SWIFT_NAME(init(coder:));
@property(nonatomic, weak, nullable) id<MTKViewDelegate> delegate;
@property(nonatomic, strong, nullable) id<MTLDevice> device;
@property(nonatomic, readonly, nullable) id<MTLDevice> preferredDevice;
@property(nonatomic, readonly, nullable) id<CAMetalDrawable> currentDrawable;
@property(nonatomic) BOOL framebufferOnly;
@property(nonatomic) MTLTextureUsage depthStencilAttachmentTextureUsage;
@property(nonatomic) MTLTextureUsage multisampleColorAttachmentTextureUsage;
@property(nonatomic) BOOL presentsWithTransaction;
@property(nonatomic) MTLPixelFormat colorPixelFormat;
@property(nonatomic) MTLPixelFormat depthStencilPixelFormat;
@property(nonatomic) MTLStorageMode depthStencilStorageMode;
@property(nonatomic) NSUInteger sampleCount;
@property(nonatomic) MTLClearColor clearColor;
@property(nonatomic) double clearDepth;
@property(nonatomic) uint32_t clearStencil;
@property(nonatomic, readonly, nullable) id<MTLTexture> depthStencilTexture;
@property(nonatomic, readonly, nullable) id<MTLTexture> multisampleColorTexture;
@property(nonatomic, readonly, nullable) MTLRenderPassDescriptor *currentRenderPassDescriptor;
@property(nonatomic) NSInteger preferredFramesPerSecond;
@property(nonatomic) BOOL enableSetNeedsDisplay;
@property(nonatomic) BOOL autoResizeDrawable;
@property(nonatomic) CGSize drawableSize;
@property(nonatomic, readonly) CGSize preferredDrawableSize;
@property(nonatomic, getter=isPaused) BOOL paused;
- (void)releaseDrawables;
- (void)draw;
@end

typedef NSString *MTKTextureLoaderError NS_TYPED_ENUM;
typedef NSString *MTKTextureLoaderOption NS_TYPED_ENUM;
typedef NSString *MTKTextureLoaderCubeLayout NS_TYPED_ENUM;
typedef NSString *MTKTextureLoaderOrigin NS_TYPED_ENUM;
typedef void (^MTKTextureLoaderCallback)(id<MTLTexture> _Nullable texture, NSError *_Nullable error);
typedef void (^MTKTextureLoaderArrayCallback)(NSArray<id<MTLTexture>> *textures, NSError *_Nullable error);
FOUNDATION_EXPORT MTKTextureLoaderError const MTKTextureLoaderErrorDomain, MTKTextureLoaderErrorKey;
FOUNDATION_EXPORT MTKTextureLoaderOption const MTKTextureLoaderOptionAllocateMipmaps, MTKTextureLoaderOptionGenerateMipmaps, MTKTextureLoaderOptionSRGB,
    MTKTextureLoaderOptionTextureUsage, MTKTextureLoaderOptionTextureCPUCacheMode, MTKTextureLoaderOptionTextureStorageMode, MTKTextureLoaderOptionCubeLayout,
    MTKTextureLoaderOptionOrigin, MTKTextureLoaderOptionLoadAsArray;
FOUNDATION_EXPORT MTKTextureLoaderCubeLayout const MTKTextureLoaderCubeLayoutVertical;
FOUNDATION_EXPORT MTKTextureLoaderOrigin const MTKTextureLoaderOriginTopLeft, MTKTextureLoaderOriginBottomLeft, MTKTextureLoaderOriginFlippedVertically;
@interface MTKTextureLoader : NSObject
@property(nonatomic, readonly) id<MTLDevice> device;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithDevice:(id<MTLDevice>)device NS_SWIFT_NAME(init(device:));
- (void)newTextureWithContentsOfURL:(NSURL *)URL options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
                  completionHandler:(MTKTextureLoaderCallback)completionHandler NS_SWIFT_NAME(newTexture(URL:options:completionHandler:));
- (void)newTextureWithData:(NSData *)data options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
         completionHandler:(MTKTextureLoaderCallback)completionHandler NS_SWIFT_NAME(newTexture(data:options:completionHandler:));
- (void)newTextureWithCGImage:(CGImageRef)cgImage options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
            completionHandler:(MTKTextureLoaderCallback)completionHandler NS_SWIFT_NAME(newTexture(cgImage:options:completionHandler:));
- (void)newTextureWithName:(NSString *)name scaleFactor:(CGFloat)scaleFactor bundle:(nullable NSBundle *)bundle
                   options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options completionHandler:(MTKTextureLoaderCallback)completionHandler
    NS_SWIFT_NAME(newTexture(name:scaleFactor:bundle:options:completionHandler:));
- (void)newTexturesWithContentsOfURLs:(NSArray<NSURL *> *)URLs options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
                    completionHandler:(MTKTextureLoaderArrayCallback)completionHandler NS_SWIFT_NAME(newTextures(URLs:options:completionHandler:));
- (nullable id<MTLTexture>)newTextureWithContentsOfURL:(NSURL *)URL options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error
    NS_SWIFT_NAME(newTexture(URL:options:));
- (nullable id<MTLTexture>)newTextureWithData:(NSData *)data options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error
    NS_SWIFT_NAME(newTexture(data:options:));
- (nullable id<MTLTexture>)newTextureWithCGImage:(CGImageRef)cgImage options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error
    NS_SWIFT_NAME(newTexture(cgImage:options:));
- (nullable id<MTLTexture>)newTextureWithName:(NSString *)name scaleFactor:(CGFloat)scaleFactor bundle:(nullable NSBundle *)bundle
                                      options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options error:(NSError **)error
    NS_SWIFT_NAME(newTexture(name:scaleFactor:bundle:options:));
- (NSArray<id<MTLTexture>> *)newTexturesWithContentsOfURLs:(NSArray<NSURL *> *)URLs options:(nullable NSDictionary<MTKTextureLoaderOption, id> *)options
                                                     error:(NSError **)error NS_SWIFT_NAME(newTextures(URLs:options:error:));
@end
NS_ASSUME_NONNULL_END
#endif
