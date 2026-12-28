// Shared by the files of Metal: how descriptors are copied, and the objects behind the protocols.
#ifndef METAL_PRIVATE_H
#define METAL_PRIVATE_H
#import <Metal/Metal.h>
#include <os/lock.h>
#include "apx.h"
#include "gpu.h"
#import "IOSurface_Private.h"

NSString *ApxText(const char *c);  // never nil: what is not UTF-8 is read as Latin-1
NSError *ApxMetalError(NSErrorDomain domain, NSInteger code, NSString *text);
// Ends the app with a sentence, as Metal does for calls that its documentation forbids and that nothing sensible can come of.
void ApxMetalMisuse(NSString *what) __attribute__((noreturn));


@protocol ApxDrawable;
@interface ApxDevice : NSObject <MTLDevice>
+ (ApxDevice *)shared;
- (void)_apxAllocated:(NSInteger)bytes;
@end

// What buffers, textures and heaps have in common.
@interface ApxResource : NSObject <MTLResource> {
 @package
  MTLResourceOptions _options;
  NSUInteger _size, _offset;
  id<MTLHeap> _heap;
  BOOL _aliasable;
  MTLPurgeableState _purgeable;
}
- (void)_apxOptions:(MTLResourceOptions)options size:(NSUInteger)size heap:(id<MTLHeap>)heap offset:(NSUInteger)offset;
@end
@interface ApxBuffer : ApxResource <MTLBuffer> {
 @package
  uint8_t *_bytes;
  NSUInteger _length;
}
// `memory`: of a heap or the app's; NULL: of its own, all zero.
- (instancetype)initWithLength:(NSUInteger)length options:(MTLResourceOptions)options memory:(void *)memory heap:(id<MTLHeap>)heap offset:(NSUInteger)offset
                          done:(void (^)(void *, NSUInteger))done;
@end
@interface ApxTexture : ApxResource <MTLTexture> {
 @package
  GxTexture _gx;
  GxTexture _plain;  // what shaders read of a texture in ASTC or PVRTC: the same as RGBA8, made anew where it is written. Without a format: there is none
  void *_plainMemory;
  MTLTextureDescriptor *_shape;
  id _keeps;  // what owns the pixels: a buffer, another texture, a pixel buffer; nil: itself
  void *_memory;
  NSUInteger _parentLevel, _parentSlice, _row, _start;
  uint64_t _handle;
  BOOL _framebufferOnly;
  __weak id<ApxDrawable> _drawable;
  IOSurface *_surface;  // whose memory it is, or nil
  NSUInteger _plane;
}
+ (NSUInteger)sizeFor:(MTLTextureDescriptor *)d;
- (instancetype)initWithDescriptor:(MTLTextureDescriptor *)d memory:(void *)memory heap:(id<MTLHeap>)heap offset:(NSUInteger)offset;
- (instancetype)initWithDescriptor:(MTLTextureDescriptor *)d bytes:(void *)bytes row:(NSUInteger)row keeping:(id)owner;  // one level, someone's memory
- (void)_apxCheck:(MTLRegion)r level:(NSUInteger)level slice:(NSUInteger)slice;  // ends the app when it lies outside
- (uint8_t *)_apxAt:(MTLOrigin)o level:(NSUInteger)level slice:(NSUInteger)slice;  // y in rows of blocks
- (void)_apxDecode:(MTLRegion)r level:(NSUInteger)level slice:(NSUInteger)slice;  // after a write into the region
- (void)_apxCopy:(uint8_t *)bytes row:(NSUInteger)row image:(NSUInteger)image region:(MTLRegion)r level:(NSUInteger)level slice:(NSUInteger)slice in:(BOOL)in;
@end
size_t ApxBlocks(const GxFormat *f, size_t pixels, BOOL high);  // how many go across, or down; PVRTC has two at least
NSString *ApxTextureFault(MTLTextureDescriptor *d);  // why there can be no such texture, or nil
@interface ApxHeap : NSObject <MTLHeap>
- (instancetype)initWithDescriptor:(MTLHeapDescriptor *)d;
- (void)_apxGiveBack:(NSUInteger)offset size:(NSUInteger)size;
@end
@interface ApxSamplerState : NSObject <MTLSamplerState> {
 @package
  GxSampler _gx;
  uint64_t _handle;
}
- (uint64_t)_apxHandleFrom:(float)least to:(float)most;  // the same with other limits of the level
- (instancetype)initWithDescriptor:(MTLSamplerDescriptor *)d;
@end
@class ApxCommandBuffer;
@interface ApxCommandQueue : NSObject <MTLCommandQueue> {
 @package
  dispatch_semaphore_t _places;  // for command buffers that are not done
  dispatch_queue_t _tell;  // runs completion handlers, in their order: the queue goes on, whatever they wait for
}
- (instancetype)initWithMax:(NSUInteger)max;
- (void)_apxLineUp:(ApxCommandBuffer *)buffer;
- (void)_apxStart;  // runs what is committed and has nobody before it
@end
// What a drawable tells the command buffers that write to it.
@protocol ApxDrawable <MTLDrawable>
- (void)_apxWillBeWritten;
- (void)_apxWritten;
@end
@interface ApxEvent : NSObject <MTLSharedEvent>
- (BOOL)_apxWait:(uint64_t)value;  // NO: nobody signalled it for long
@end

// ---- Shaders ----
#include "gpu_msl.h"
#include "gpu_air.h"
@interface ApxLibrary : NSObject <MTLLibrary> {
 @package
  MtLibrary *_l;
  AirLibrary *_air;  // instead of it, when Xcode compiled the library
}
- (instancetype)initWithSource:(NSString *)source options:(MTLCompileOptions *)options error:(NSError **)error;
- (instancetype)initWithCompiled:(NSData *)data name:(NSString *)name error:(NSError **)error;
- (id<MTLFunction>)_apxFunction:(NSString *)name values:(MTLFunctionConstantValues *)values error:(NSError **)error;
@end
@interface ApxFunction : NSObject <MTLFunction> {
 @package
  ApxLibrary *_library;
  GxProgram *_program;
  const MtFunction *_info;
  NSString *_name;
}
@end
@interface ApxRenderPipeline : NSObject <MTLRenderPipelineState> {
 @package
  ApxFunction *_vertex, *_fragment;
  NSString *_label;
  GxLink *_link;
  GxDraw _draw;  // what a pipeline says of a draw
}
@end
@interface ApxComputePipeline : NSObject <MTLComputePipelineState> {
 @package
  ApxFunction *_function;
  NSString *_label;
  GxDispatch _dispatch;
  NSUInteger _most;
}
@end
@interface ApxDepthStencil : NSObject <MTLDepthStencilState> {
 @package
  GxDraw _draw;
}
- (instancetype)initWithDescriptor:(MTLDepthStencilDescriptor *)d;
@end
@interface MTLSharedEventHandle ()
@property(strong) ApxEvent *_apxEvent;
@end
@interface ApxDevice (Shaders)
@end
id<MTLArgumentEncoder> ApxArgumentEncoderFor(const MtType *type, ApxLibrary *whose) NS_RETURNS_RETAINED;
#endif
