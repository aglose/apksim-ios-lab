// Keep node configuration for the app, without executing render callbacks.
#import <AVFAudio/AVFAudio.h>
#import <AVFoundation/AVFoundation.h>
#import "ApxSystem_Private.h"

@implementation AVAudioApplication {
  BOOL _muted;
}
+ (AVAudioApplication *)sharedInstance {
  static AVAudioApplication *app;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ app = [AVAudioApplication new]; });
  return app;
}
- (AVAudioApplicationRecordPermission)recordPermission {
  return (AVAudioApplicationRecordPermission)AVAudioSession.sharedInstance.recordPermission;
}
+ (void)requestRecordPermissionWithCompletionHandler:(void (^)(BOOL))response {
  [AVAudioSession.sharedInstance requestRecordPermission:response];
}
- (BOOL)isInputMuted { @synchronized (self) { return _muted; } }
- (BOOL)setInputMuted:(BOOL)muted error:(NSError **)error {
  @synchronized (self) {
    if (_muted == muted) return YES;
    _muted = muted;
  }
  [NSNotificationCenter.defaultCenter postNotificationName:AVAudioApplicationInputMuteStateChangeNotification
                                                     object:self userInfo:@{AVAudioApplicationMuteStateKey:@(muted)}];
  return YES;
}
@end

@implementation AVAudioSourceNode {
  AVAudioFormat *_sourceFormat;
  AVAudioSourceNodeRenderBlock _render;
}
- (instancetype)initWithRenderBlock:(AVAudioSourceNodeRenderBlock)block {
  return [self initWithFormat:nil renderBlock:block];
}
- (instancetype)initWithFormat:(AVAudioFormat *)format renderBlock:(AVAudioSourceNodeRenderBlock)block {
  if ((self = [super init])) {
    _volume = 1;
    _render = [block copy];
    _sourceFormat = format;
  }
  return self;
}
- (NSUInteger)numberOfInputs { return 0; }
- (AVAudioFormat *)outputFormatForBus:(AVAudioNodeBus)bus {
  return _sourceFormat ?: [super outputFormatForBus:bus];
}
- (void)_apxRunning:(BOOL)running {
  if (running) apx_gap("AVAudioSourceNode: render block is not called");
}
@end

@implementation AVAudioSinkNode {
  AVAudioSinkNodeReceiverBlock _receive;
}
- (instancetype)initWithReceiverBlock:(AVAudioSinkNodeReceiverBlock)block {
  if ((self = [super init])) _receive = [block copy];
  return self;
}
- (NSUInteger)numberOfOutputs { return 0; }
- (void)_apxRunning:(BOOL)running {
  if (running) apx_gap("AVAudioSinkNode: receiver block is not called");
}
@end

@implementation AVAudioUnit {
  AudioComponentDescription _component;
}
- (instancetype)_initApxDescription:(AudioComponentDescription)desc {
  if ((self = [super init])) _component = desc;
  return self;
}
- (AudioComponentDescription)audioComponentDescription {
  if (!_component.componentType) apx_gap("AVAudioUnit: no system audio component");
  return _component;
}
- (void)_apxRunning:(BOOL)running {
  if (running) apx_gap("AVAudioUnit: effect parameters are stored without signal processing");
}
@end
@implementation AVAudioUnitEffect
- (instancetype)initWithAudioComponentDescription:(AudioComponentDescription)desc {
  return [super _initApxDescription:desc];
}
@end
@implementation AVAudioUnitTimeEffect
- (instancetype)initWithAudioComponentDescription:(AudioComponentDescription)desc {
  return [super _initApxDescription:desc];
}
@end

// UNDOCUMENTED: out-of-range settings saturate at the documented endpoints.
// A band starts bypassed at 1 kHz with one octave of bandwidth.
#define PARAMETER(name, Name, low, high) \
  @synthesize name = _##name; \
  - (float)name { @synchronized (self) { return _##name; } } \
  - (void)set##Name:(float)value { @synchronized (self) { _##name = MAX(low, MIN(high, value)); } }
@implementation AVAudioUnitTimePitch
- (instancetype)init {
  if ((self = [super init])) {
    _rate = 1;
    _overlap = 8;
  }
  return self;
}
PARAMETER(rate, Rate, 1.f / 32, 32)
PARAMETER(overlap, Overlap, 3, 32)
PARAMETER(pitch, Pitch, -2400, 2400)
@end

@implementation AVAudioUnitEQFilterParameters
- (instancetype)init {
  if ((self = [super init])) {
    _frequency = 1000;
    _bandwidth = 1;
    _bypass = YES;
  }
  return self;
}
PARAMETER(frequency, Frequency, 20, AVAudioSession.sharedInstance.sampleRate / 2)
PARAMETER(bandwidth, Bandwidth, 0.05f, 5)
PARAMETER(gain, Gain, -96, 24)
@end

@implementation AVAudioUnitEQ
- (instancetype)init { return [self initWithNumberOfBands:1]; }
- (instancetype)initWithNumberOfBands:(NSUInteger)count {
  if ((self = [super init])) {
    NSMutableArray *bands = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; ++i) [bands addObject:[AVAudioUnitEQFilterParameters new]];
    _bands = [bands copy];
  }
  return self;
}
PARAMETER(globalGain, GlobalGain, -96, 24)
@end

// No sample codec or file writer. In particular, do not create or truncate a
// destination before returning the unsupported-operation error.
static void fileError(NSError **error) {
  apx_gap("AVAudioFile: sample file reading and writing are unavailable");
  if (error) *error = [NSError errorWithDomain:AVFoundationErrorDomain code:AVErrorOperationNotSupportedForAsset
                                      userInfo:@{NSLocalizedDescriptionKey:@"The runner cannot read or write audio samples."}];
}
@implementation AVAudioFile
- (instancetype)initForReading:(NSURL *)url error:(NSError **)error {
  fileError(error);
  return nil;
}
- (instancetype)initForReading:(NSURL *)url commonFormat:(AVAudioCommonFormat)format
                   interleaved:(BOOL)interleaved error:(NSError **)error {
  fileError(error);
  return nil;
}
- (instancetype)initForWriting:(NSURL *)url settings:(NSDictionary *)settings error:(NSError **)error {
  fileError(error);
  return nil;
}
- (instancetype)initForWriting:(NSURL *)url settings:(NSDictionary *)settings commonFormat:(AVAudioCommonFormat)format
                   interleaved:(BOOL)interleaved error:(NSError **)error {
  fileError(error);
  return nil;
}
@end
