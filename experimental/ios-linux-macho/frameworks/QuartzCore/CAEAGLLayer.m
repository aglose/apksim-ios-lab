// OpenGL ES is not there. An app that links it starts all the same: its layer stays empty and it gets no context, as on a
// device whose hardware lacks the version asked for.
#import "QuartzCore_Private.h"
#include "apx.h"

NSString *const kEAGLColorFormatRGBA8 = @"EAGLColorFormatRGBA8", *const kEAGLColorFormatRGB565 = @"EAGLColorFormat565",
         *const kEAGLDrawablePropertyColorFormat = @"EAGLDrawablePropertyColorFormat",
         *const kEAGLDrawablePropertyRetainedBacking = @"EAGLDrawablePropertyRetainedBacking";

@interface CAEAGLLayer : CALayer
@property(copy) NSDictionary *drawableProperties;
@property BOOL presentsWithTransaction;
@end
@implementation CAEAGLLayer
@end

@interface EAGLContext : NSObject
@end
@implementation EAGLContext
- (instancetype)initWithAPI:(NSUInteger)api sharegroup:(id)group {
  (void)group;
  char what[60];
  snprintf(what, sizeof what, "EAGLContext: OpenGL ES %d is not available", (int)api);
  apx_gap(what);
  return nil;
}
- (instancetype)initWithAPI:(NSUInteger)api { return [self initWithAPI:api sharegroup:nil]; }
- (instancetype)init { return [self initWithAPI:1 sharegroup:nil]; }
+ (EAGLContext *)currentContext { return nil; }
+ (BOOL)setCurrentContext:(EAGLContext *)context { return context == nil; }
@end
