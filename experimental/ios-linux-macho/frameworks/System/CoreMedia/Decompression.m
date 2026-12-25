// VideoToolbox's decoding session, over the decoders of the plugin "video" (runtime/media_decoder.h).
//
// They give pictures in the order in which they are shown. A stream without B-frames, which is what apps send here live, has each picture ready
// when its data was decoded, as on a phone; one with B-frames has them later, with the right time and the right context.
#include <VideoToolbox/VideoToolbox.h>
#include "Buffer_Private.h"
#import "../AVFoundation/Film.h"

@interface ApxDecodingFrame : NSObject {
 @package
  void *_context;
  CMTime _shown, _length;
  VTDecodeInfoFlags _flags;
}
@end
@implementation ApxDecodingFrame
@end

@interface ApxDecodingSession : NSObject {
 @package
  const ApxMediaDecoder *_table;
  ApxDecoder *_decoder;  // the queue's, as all that follows
  VTDecompressionOutputCallbackRecord _to;
  NSDictionary *_attributes;
  id _format;
  NSMutableDictionary<NSNumber *, ApxDecodingFrame *> *_waiting;
  int64_t _tag;
  BOOL _ended;
  dispatch_queue_t _queue;
  int _invalid;
}
@end
static void queueKey(void) {}
@implementation ApxDecodingSession
- (CFTypeID)_cfTypeID { return (CFTypeID)(__bridge void *)self.class; }
- (void)dealloc {
  if (_decoder) _table->close(_decoder);
}
- (void)now:(dispatch_block_t)block {  // a callback may call back
  if (dispatch_get_specific((void *)queueKey) == (__bridge void *)self) block();
  else dispatch_sync(_queue, block);
}
- (void)tell:(ApxDecodingFrame *)f status:(OSStatus)status picture:(CVPixelBufferRef)picture {
  if (_to.decompressionOutputCallback && !__atomic_load_n(&_invalid, __ATOMIC_SEQ_CST))
    _to.decompressionOutputCallback(_to.decompressionOutputRefCon, f->_context, status, f->_flags | (picture ? 0 : kVTDecodeInfo_FrameDropped), picture, f->_shown, f->_length);
}
- (void)take {
  ApxPictureInfo info;
  ApxPicture *p;
  while ((p = _table->picture(_decoder, &info))) @autoreleasepool {
    ApxDecodingFrame *f = _waiting[@(info.tag)];
    [_waiting removeObjectForKey:@(info.tag)];
    if (f && !(f->_flags & 1u << 31)) {
      CVPixelBufferRef b = ApxPictureCopyBuffer(_table, p, &info, (int[]){0, 0, info.width, info.height}, info.height >= 720 ? 1 : 6, 0, _attributes);
      [self tell:f status:b ? 0 : kVTPixelTransferNotSupportedErr picture:b];
      CVPixelBufferRelease(b);
    }
    _table->drop(p);
  }
}
- (void)decode:(CMSampleBufferRef)sample context:(void *)context show:(BOOL)show later:(BOOL)later {
  size_t size = CMSampleBufferGetTotalSampleSize(sample);
  CMBlockBufferRef data = CMSampleBufferGetDataBuffer(sample);
  size_t length = data ? CMBlockBufferGetDataLength(data) : 0;
  if (size && size < length) length = size;
  ApxDecodingFrame *f = [ApxDecodingFrame new];
  f->_context = context;
  f->_shown = CMSampleBufferGetPresentationTimeStamp(sample);
  f->_length = CMSampleBufferGetDuration(sample);
  f->_flags = (later ? kVTDecodeInfo_Asynchronous : 0);
  NSMutableData *bytes = length && length <= 64 << 20 ? [NSMutableData dataWithLength:length] : nil;
  if (!bytes || CMBlockBufferCopyDataBytes(data, 0, length, bytes.mutableBytes)) {
    [self tell:f status:kVTVideoDecoderBadDataErr picture:NULL];
    return;
  }
  if (_ended) {  // it was emptied: only a key picture goes on from here
    _table->reset(_decoder);
    _ended = NO;
  }
  int64_t tag = _tag++;
  if (!show) f->_flags |= 1u << 31;
  _waiting[@(tag)] = f;
  if (_table->send(_decoder, bytes.bytes, bytes.length, tag, 0)) {
    [_waiting removeObjectForKey:@(tag)];
    if (show) [self tell:f status:kVTVideoDecoderBadDataErr picture:NULL];
  }
  [self take];
  if (_waiting[@(tag)] && show) apx_gap("VideoToolbox: a stream with B-frames (its pictures come later than their data, in the order in which they are shown)");
  // What never came: a decoder keeps no more than 16 pictures back.
  for (NSNumber *n in _waiting.allKeys) {
    if (n.longLongValue > tag - 32) continue;
    ApxDecodingFrame *lost = _waiting[n];
    [_waiting removeObjectForKey:n];
    if (!(lost->_flags & 1u << 31)) [self tell:lost status:kVTVideoDecoderBadDataErr picture:NULL];
  }
}
- (void)finish {
  if (_ended || !_waiting.count) return;
  _ended = YES;
  _table->send(_decoder, NULL, 0, 0, 0);
  [self take];
}
@end
static ApxDecodingSession *of(VTDecompressionSessionRef s) {
  id o = (__bridge id)s;
  return [o isKindOfClass:ApxDecodingSession.class] && !__atomic_load_n(&((ApxDecodingSession *)o)->_invalid, __ATOMIC_SEQ_CST) ? o : nil;
}

OSStatus VTDecompressionSessionCreate(CFAllocatorRef a, CMVideoFormatDescriptionRef format, CFDictionaryRef decoder, CFDictionaryRef image,
                                      const VTDecompressionOutputCallbackRecord *callback, VTDecompressionSessionRef *out) {
  if (!out) return kVTParameterErr;
  *out = NULL;
  if (!format || CMFormatDescriptionGetMediaType(format) != kCMMediaType_Video) return kVTParameterErr;
  const ApxMediaDecoder *table = apx_media_decoder();
  if (!table) return kVTCouldNotFindVideoDecoderErr;
  FourCharCode codec = CMFormatDescriptionGetMediaSubType(format);
  if (!table->can(codec)) {
    apx_gap([NSString stringWithFormat:@"VideoToolbox: no decoder for '%@' (the plugin \"video\" has it if VIDEO_DECODERS says so)", ApxMediaCode(codec)].UTF8String);
    return kVTCouldNotFindVideoDecoderErr;
  }
  NSDictionary *atoms = (__bridge NSDictionary *)CMFormatDescriptionGetExtension(format, kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms);
  id config = [atoms isKindOfClass:NSDictionary.class] ? atoms[@"avcC"] ?: atoms[@"hvcC"] : nil;
  if ([config isKindOfClass:NSArray.class]) config = [config firstObject];
  if (![config isKindOfClass:NSData.class]) config = nil;
  if (!config && codec != 'vp09') return kVTVideoDecoderBadDataErr;  // without its parameter sets nothing says how long the parts of a sample are
  ApxDecodingSession *s = [ApxDecodingSession new];
  s->_table = table;
  s->_decoder = table->open(&(ApxDecoderSetup){.codec = codec, .config = [config bytes], .configSize = [config length]});
  if (!s->_decoder) return kVTVideoDecoderBadDataErr;
  if (callback) s->_to = *callback;
  s->_attributes = [(__bridge NSDictionary *)image copy];
  s->_format = ns(format);
  s->_waiting = [NSMutableDictionary dictionary];
  s->_queue = dispatch_queue_create("apksim.decoding", NULL);
  dispatch_queue_set_specific(s->_queue, (void *)queueKey, (__bridge void *)s, NULL);
  *out = (VTDecompressionSessionRef)CFBridgingRetain(s);
  return 0;
}
void VTDecompressionSessionInvalidate(VTDecompressionSessionRef session) {
  ApxDecodingSession *s = of(session);
  if (!s) return;
  [s now:^{ __atomic_store_n(&s->_invalid, 1, __ATOMIC_SEQ_CST); }];
}
OSStatus VTDecompressionSessionDecodeFrame(VTDecompressionSessionRef session, CMSampleBufferRef b, VTDecodeFrameFlags flags, void *context, VTDecodeInfoFlags *out) {
  ApxDecodingSession *s = of(session);
  if (!s) return kVTInvalidSessionErr;
  if (!b) return kVTParameterErr;
  BOOL later = (flags & kVTDecodeFrame_EnableAsynchronousDecompression) != 0, show = !(flags & kVTDecodeFrame_DoNotOutputFrame);
  if (out) *out = later ? kVTDecodeInfo_Asynchronous : 0;
  id keep = ns(b);
  dispatch_block_t work = ^{ [s decode:(__bridge CMSampleBufferRef)keep context:context show:show later:later]; };
  if (later) dispatch_async(s->_queue, work);
  else [s now:work];
  return 0;
}
OSStatus VTDecompressionSessionFinishDelayedFrames(VTDecompressionSessionRef session) {
  ApxDecodingSession *s = of(session);
  if (!s) return kVTInvalidSessionErr;
  [s now:^{ [s finish]; }];
  return 0;
}
OSStatus VTDecompressionSessionWaitForAsynchronousFrames(VTDecompressionSessionRef session) { return VTDecompressionSessionFinishDelayedFrames(session); }
Boolean VTDecompressionSessionCanAcceptFormatDescription(VTDecompressionSessionRef session, CMFormatDescriptionRef format) {
  ApxDecodingSession *s = of(session);
  return s && format && CMFormatDescriptionEqual((__bridge CMFormatDescriptionRef)s->_format, format);
}
// Nothing here is hardware. An app that asks wants to know whether films of that kind play.
Boolean VTIsHardwareDecodeSupported(CMVideoCodecType codec) {
  const ApxMediaDecoder *table = apx_media_decoder();
  return table && table->can(codec);
}
