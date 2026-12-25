#import <AVFAudio/AVFAudio.h>
#import "ApxSystem_Private.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

static AVAudioCommonFormat pcm(BOOL floating, UInt32 bits) {
  if (floating) return bits == 32 ? AVAudioPCMFormatFloat32 : bits == 64 ? AVAudioPCMFormatFloat64 : AVAudioOtherFormat;
  return bits == 16 ? AVAudioPCMFormatInt16 : bits == 32 ? AVAudioPCMFormatInt32 : AVAudioOtherFormat;
}
@implementation AVAudioFormat {
  AudioStreamBasicDescription _asbd;
}
- (instancetype)initStandardFormatWithSampleRate:(double)rate channels:(AVAudioChannelCount)channels {
  return [self initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:rate channels:channels interleaved:NO];
}
- (instancetype)initWithCommonFormat:(AVAudioCommonFormat)format sampleRate:(double)rate
                            channels:(AVAudioChannelCount)channels interleaved:(BOOL)interleaved {
  if (format < AVAudioPCMFormatFloat32 || format > AVAudioPCMFormatInt32 || !channels || channels > 1024 ||
      !isfinite(rate) || rate <= 0 || !(self = [super init])) return nil;
  _commonFormat = format;
  _sampleRate = rate;
  _channelCount = channels;
  _interleaved = interleaved;
  _standard = !interleaved && format == AVAudioPCMFormatFloat32;
  BOOL floating = format == AVAudioPCMFormatFloat32 || format == AVAudioPCMFormatFloat64;
  UInt32 bytes = format == AVAudioPCMFormatFloat64 ? 8 : format == AVAudioPCMFormatInt16 ? 2 : 4;
  UInt32 frame = bytes * (interleaved ? channels : 1);
  UInt32 flags = kAudioFormatFlagIsPacked | (floating ? kAudioFormatFlagIsFloat : kAudioFormatFlagIsSignedInteger) |
                 (interleaved ? 0 : kAudioFormatFlagIsNonInterleaved);
  _asbd = (AudioStreamBasicDescription){rate, kAudioFormatLinearPCM, flags, frame, 1, frame, channels, bytes * 8, 0};
  return self;
}
- (instancetype)initWithStreamDescription:(const AudioStreamBasicDescription *)desc {
  if (!desc || desc->mFormatID != kAudioFormatLinearPCM || (desc->mFormatFlags & kAudioFormatFlagIsBigEndian)) return nil;
  BOOL floating = (desc->mFormatFlags & kAudioFormatFlagIsFloat) != 0;
  if (!floating && !(desc->mFormatFlags & kAudioFormatFlagIsSignedInteger)) return nil;
  self = [self initWithCommonFormat:pcm(floating, desc->mBitsPerChannel) sampleRate:desc->mSampleRate
                          channels:desc->mChannelsPerFrame interleaved:!(desc->mFormatFlags & kAudioFormatFlagIsNonInterleaved)];
  if (!self || desc->mBytesPerFrame != _asbd.mBytesPerFrame || desc->mFramesPerPacket != 1 ||
      desc->mBytesPerPacket != _asbd.mBytesPerPacket) return nil;
  return self;
}
- (instancetype)initWithSettings:(NSDictionary *)s {
  if ([s[AVFormatIDKey] unsignedIntValue] != kAudioFormatLinearPCM || [s[AVLinearPCMIsBigEndianKey] boolValue]) return nil;
  return [self initWithCommonFormat:pcm([s[AVLinearPCMIsFloatKey] boolValue], [s[AVLinearPCMBitDepthKey] unsignedIntValue])
                        sampleRate:[s[AVSampleRateKey] doubleValue] channels:[s[AVNumberOfChannelsKey] unsignedIntValue]
                       interleaved:![s[AVLinearPCMIsNonInterleaved] boolValue]];
}
- (NSDictionary *)settings {
  return @{AVFormatIDKey:@(kAudioFormatLinearPCM), AVSampleRateKey:@(_sampleRate), AVNumberOfChannelsKey:@(_channelCount),
           AVLinearPCMBitDepthKey:@(_asbd.mBitsPerChannel), AVLinearPCMIsBigEndianKey:@NO,
           AVLinearPCMIsFloatKey:@((_asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0),
           AVLinearPCMIsNonInterleaved:@(!_interleaved)};
}
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder { [coder encodeObject:self.settings forKey:@"settings"]; }
- (instancetype)initWithCoder:(NSCoder *)coder {
  NSSet *kinds = [NSSet setWithObjects:NSDictionary.class, NSString.class, NSNumber.class, nil];
  return [self initWithSettings:[coder decodeObjectOfClasses:kinds forKey:@"settings"]];
}
- (const AudioStreamBasicDescription *)streamDescription { return &_asbd; }
- (NSUInteger)hash { return _commonFormat ^ (_channelCount << 8); }
- (BOOL)isEqual:(AVAudioFormat *)other {
  return [other isKindOfClass:AVAudioFormat.class] && _commonFormat == other.commonFormat && _sampleRate == other.sampleRate &&
         _channelCount == other.channelCount && _interleaved == other.interleaved;
}
@end

// Two views of one allocation: valid bytes for readers and total capacity for
// writers. The per-channel pointers address the first sample in either layout.
@implementation AVAudioBuffer {
 @protected
  void *_data;
  void **_channels;
}
- (instancetype)_initApxFormat:(AVAudioFormat *)format capacity:(AVAudioFrameCount)capacity {
  UInt32 channels = format.channelCount, planes = format.interleaved ? 1 : channels;
  if (!channels || !capacity || !format.commonFormat || !(self = [super init])) return nil;
  uint64_t bytes = (uint64_t)format.streamDescription->mBytesPerFrame * capacity;
  if (bytes > UINT32_MAX || bytes * planes > SIZE_MAX) return nil;
  _format = format;
  size_t size = sizeof(AudioBufferList) + (planes - 1) * sizeof(AudioBuffer);
  AudioBufferList *read = calloc(1, size);
  _audioBufferList = read;
  _mutableAudioBufferList = calloc(1, size);
  _channels = calloc(channels, sizeof(void *));
  _data = calloc(planes, bytes);
  if (!read || !_mutableAudioBufferList || !_channels || !_data) return nil;
  read->mNumberBuffers = _mutableAudioBufferList->mNumberBuffers = planes;
  for (UInt32 i = 0; i < planes; ++i) {
    read->mBuffers[i] = (AudioBuffer){format.interleaved ? channels : 1, 0, (char *)_data + bytes*i};
    _mutableAudioBufferList->mBuffers[i] = read->mBuffers[i];
    _mutableAudioBufferList->mBuffers[i].mDataByteSize = (UInt32)bytes;
  }
  for (UInt32 c = 0; c < channels; ++c)
    _channels[c] = (char *)_data + c * (format.interleaved ? format.streamDescription->mBitsPerChannel / 8 : bytes);
  return self;
}
- (void)dealloc {
  free(_data);
  free(_channels);
  free((void *)_audioBufferList);
  free(_mutableAudioBufferList);
}
- (id)copyWithZone:(NSZone *)zone { return [self mutableCopyWithZone:zone]; }
- (id)mutableCopyWithZone:(NSZone *)zone {
  if (![self isKindOfClass:AVAudioPCMBuffer.class]) return nil;
  AVAudioPCMBuffer *source = (AVAudioPCMBuffer *)self;
  AVAudioPCMBuffer *result = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_format frameCapacity:source.frameCapacity];
  if (!result) return nil;
  result.frameLength = source.frameLength;
  for (UInt32 i = 0; i < _audioBufferList->mNumberBuffers; ++i)
    memcpy(result.audioBufferList->mBuffers[i].mData, _audioBufferList->mBuffers[i].mData, _audioBufferList->mBuffers[i].mDataByteSize);
  return result;
}
@end
@implementation AVAudioPCMBuffer
- (instancetype)initWithPCMFormat:(AVAudioFormat *)format frameCapacity:(AVAudioFrameCount)capacity {
  if ((self = [super _initApxFormat:format capacity:capacity])) {
    _frameCapacity = capacity;
    _stride = format.interleaved ? format.channelCount : 1;
  }
  return self;
}
@synthesize frameLength = _frameLength;
- (AVAudioFrameCount)frameLength { return _frameLength; }
- (void)setFrameLength:(AVAudioFrameCount)frames {
  if (frames > _frameCapacity) [NSException raise:NSInvalidArgumentException format:@"Audio buffer capacity exceeded."];
  _frameLength = frames;
  AudioBufferList *list = (AudioBufferList *)self.audioBufferList;
  for (UInt32 i = 0; i < list->mNumberBuffers; ++i) list->mBuffers[i].mDataByteSize = frames * self.format.streamDescription->mBytesPerFrame;
}
- (float *const *)floatChannelData { return self.format.commonFormat == AVAudioPCMFormatFloat32 ? (float *const *)_channels : NULL; }
- (int16_t *const *)int16ChannelData { return self.format.commonFormat == AVAudioPCMFormatInt16 ? (int16_t *const *)_channels : NULL; }
- (int32_t *const *)int32ChannelData { return self.format.commonFormat == AVAudioPCMFormatInt32 ? (int32_t *const *)_channels : NULL; }
@end

@implementation AVAudioConverter
- (instancetype)initFromFormat:(AVAudioFormat *)from toFormat:(AVAudioFormat *)to {
  if (!from.commonFormat || !to.commonFormat || !(self = [super init])) return nil;
  _inputFormat = from;
  _outputFormat = to;
  return self;
}
- (void)reset {} // Uncompressed PCM has no decoder state.
- (BOOL)convertToBuffer:(AVAudioPCMBuffer *)output fromBuffer:(const AVAudioPCMBuffer *)input error:(NSError **)error {
  if (![input.format isEqual:_inputFormat] || ![output.format isEqual:_outputFormat] || output.frameCapacity < input.frameLength ||
      _inputFormat.sampleRate != _outputFormat.sampleRate || _inputFormat.channelCount != _outputFormat.channelCount) {
    if (error) *error = [NSError errorWithDomain:NSOSStatusErrorDomain code:kAudio_ParamError userInfo:nil];
    return NO;
  }
  for (UInt32 c = 0; c < _inputFormat.channelCount; ++c) {
    const AudioBuffer *src = &input.audioBufferList->mBuffers[_inputFormat.interleaved ? 0 : c];
    const AudioBuffer *dst = &output.audioBufferList->mBuffers[_outputFormat.interleaved ? 0 : c];
    for (UInt32 i = 0; i < input.frameLength; ++i) {
      size_t read = i * input.stride + (_inputFormat.interleaved ? c : 0);
      size_t write = i * output.stride + (_outputFormat.interleaved ? c : 0);
      double v;
      switch (_inputFormat.commonFormat) {
        case AVAudioPCMFormatInt16: v = ((int16_t *)src->mData)[read] / 32768.; break;
        case AVAudioPCMFormatInt32: v = ((int32_t *)src->mData)[read] / 2147483648.; break;
        case AVAudioPCMFormatFloat32: v = ((float *)src->mData)[read]; break;
        case AVAudioPCMFormatFloat64: v = ((double *)src->mData)[read]; break;
        default: return NO;
      }
      double bounded = isnan(v) ? 0 : MIN(1., MAX(-1., v));
      switch (_outputFormat.commonFormat) {
        case AVAudioPCMFormatInt16: ((int16_t *)dst->mData)[write] = MIN(INT16_MAX, lrint(bounded * 32768.)); break;
        case AVAudioPCMFormatInt32: ((int32_t *)dst->mData)[write] = MIN(INT32_MAX, lrint(bounded * 2147483648.)); break;
        case AVAudioPCMFormatFloat32: ((float *)dst->mData)[write] = v; break;
        case AVAudioPCMFormatFloat64: ((double *)dst->mData)[write] = v; break;
        default: return NO;
      }
    }
  }
  output.frameLength = input.frameLength;
  return YES;
}
@end
