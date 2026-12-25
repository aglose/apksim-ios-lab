// CVOpenGLESTextureCache: a texture with a copy of the pixel buffer's plane, made when it is asked for. On a device both are one piece of
// memory; here what is drawn into the texture does not reach the buffer, nor what is written to the buffer later the texture.
#import <CoreVideo/CVOpenGLESTextureCache.h>
#import <OpenGLES/ES2/glext.h>

const CFStringRef kCVOpenGLESTextureCacheMaximumTextureAgeKey = CFSTR("MaximumTextureAge");  // GUESS: the text

@interface ApxTextureCache : NSObject { @package EAGLContext *_context; }
@end
@implementation ApxTextureCache
- (CFTypeID)_cfTypeID { return (CFTypeID)(__bridge void *)self.class; }
@end
@interface ApxTexture : NSObject { @package EAGLContext *_context; CVPixelBufferRef _buffer; GLenum _target; GLuint _name; }
@end
@implementation ApxTexture
- (CFTypeID)_cfTypeID { return (CFTypeID)(__bridge void *)self.class; }
- (void)dealloc {
  EAGLContext *before = EAGLContext.currentContext;
  if ([EAGLContext setCurrentContext:_context]) glDeleteTextures(1, &_name);
  [EAGLContext setCurrentContext:before];
  CVPixelBufferRelease(_buffer);
}
@end

CVReturn CVOpenGLESTextureCacheCreate(CFAllocatorRef a, CFDictionaryRef c, EAGLContext *context, CFDictionaryRef t, CVOpenGLESTextureCacheRef *out) {
  (void)a, (void)c, (void)t;
  if (!context || !out) return kCVReturnInvalidArgument;
  ApxTextureCache *cache = [ApxTextureCache new];
  cache->_context = context;
  *out = (CVOpenGLESTextureCacheRef)CFBridgingRetain(cache);
  return kCVReturnSuccess;
}
static size_t bytes_of(GLenum format, GLenum type) {
  if (type == GL_UNSIGNED_SHORT_5_6_5 || type == GL_UNSIGNED_SHORT_4_4_4_4 || type == GL_UNSIGNED_SHORT_5_5_5_1) return 2;
  size_t one = type == GL_UNSIGNED_BYTE ? 1 : type == GL_HALF_FLOAT || type == GL_HALF_FLOAT_OES || type == GL_UNSIGNED_SHORT ? 2 : type == GL_FLOAT ? 4 : 0;
  switch (format) {
    case GL_RED: case GL_LUMINANCE: case GL_ALPHA: case GL_RED_INTEGER: return one;
    case GL_RG: case GL_LUMINANCE_ALPHA: case GL_RG_INTEGER: return one * 2;
    case GL_RGB: return one * 3;
    case GL_RGBA: case GL_BGRA: return one * 4;
  }
  return 0;
}
CVReturn CVOpenGLESTextureCacheCreateTextureFromImage(CFAllocatorRef a, CVOpenGLESTextureCacheRef cache, CVImageBufferRef image, CFDictionaryRef attributes, GLenum target,
                                                      GLint internal, GLsizei w, GLsizei h, GLenum format, GLenum type, size_t plane, CVOpenGLESTextureRef *out) {
  (void)a, (void)attributes;
  if (!cache || !image || !out) return kCVReturnInvalidArgument;
  *out = NULL;
  size_t one = bytes_of(format, type);
  BOOL planar = CVPixelBufferIsPlanar(image);
  if (!one || target != GL_TEXTURE_2D || (planar && plane >= CVPixelBufferGetPlaneCount(image))) return kCVReturnInvalidArgument;
  size_t row = planar ? CVPixelBufferGetBytesPerRowOfPlane(image, plane) : CVPixelBufferGetBytesPerRow(image);
  size_t high = planar ? CVPixelBufferGetHeightOfPlane(image, plane) : CVPixelBufferGetHeight(image);
  if (w <= 0 || h <= 0 || (size_t)w * one > row || (size_t)h > high || row % one) return kCVReturnInvalidSize;
  EAGLContext *context = ((__bridge ApxTextureCache *)cache)->_context, *before = EAGLContext.currentContext;
  if (![EAGLContext setCurrentContext:context]) return kCVReturnError;
  GLint bound = 0, unpack = 0, state[4];
  static const GLenum STATE[4] = {GL_UNPACK_ALIGNMENT, GL_UNPACK_ROW_LENGTH, GL_UNPACK_SKIP_ROWS, GL_UNPACK_SKIP_PIXELS};
  glGetIntegerv(GL_TEXTURE_BINDING_2D, &bound);
  glGetIntegerv(GL_PIXEL_UNPACK_BUFFER_BINDING, &unpack);
  for (int i = 0; i < 4; i++) { glGetIntegerv(STATE[i], &state[i]); glPixelStorei(STATE[i], i == 0 ? 1 : i == 1 ? (GLint)(row / one) : 0); }
  if (unpack) glBindBuffer(GL_PIXEL_UNPACK_BUFFER, 0);
  ApxTexture *texture = [ApxTexture new];
  texture->_context = context;
  texture->_buffer = CVPixelBufferRetain(image);
  texture->_target = target;
  glGenTextures(1, &texture->_name);
  glBindTexture(target, texture->_name);
  CVPixelBufferLockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
  while (glGetError()) {}
  glTexImage2D(target, 0, internal, w, h, 0, format, type, planar ? CVPixelBufferGetBaseAddressOfPlane(image, plane) : CVPixelBufferGetBaseAddress(image));
  GLenum error = glGetError();
  CVPixelBufferUnlockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
  glBindTexture(target, (GLuint)bound);
  if (unpack) glBindBuffer(GL_PIXEL_UNPACK_BUFFER, (GLuint)unpack);
  for (int i = 0; i < 4; i++) glPixelStorei(STATE[i], state[i]);
  [EAGLContext setCurrentContext:before];
  if (error) return kCVReturnError;
  *out = (CVOpenGLESTextureRef)CFBridgingRetain(texture);
  return kCVReturnSuccess;
}
void CVOpenGLESTextureCacheFlush(CVOpenGLESTextureCacheRef cache, uint64_t options) { (void)cache, (void)options; }  // it keeps nothing
CFTypeID CVOpenGLESTextureCacheGetTypeID(void) { return (CFTypeID)(__bridge void *)ApxTextureCache.class; }
CFTypeID CVOpenGLESTextureGetTypeID(void) { return (CFTypeID)(__bridge void *)ApxTexture.class; }
GLenum CVOpenGLESTextureGetTarget(CVOpenGLESTextureRef t) { return ((__bridge ApxTexture *)t)->_target; }
GLuint CVOpenGLESTextureGetName(CVOpenGLESTextureRef t) { return ((__bridge ApxTexture *)t)->_name; }
Boolean CVOpenGLESTextureIsFlipped(CVOpenGLESTextureRef t) { (void)t; return true; }  // the buffer's first row is the texture's
