// A silent graph. Its clock schedules completions without accessing a host audio device.
#import <AVFAudio/AVFAudio.h>
#import "ApxSystem_Private.h"
#include <mach/mach_time.h>
#include <math.h>

@implementation AVAudioTime
+ (instancetype)timeWithHostTime:(uint64_t)t { return [[self alloc] initWithHostTime:t]; }
+ (instancetype)timeWithSampleTime:(AVAudioFramePosition)t atRate:(double)rate {
  return [[self alloc] initWithSampleTime:t atRate:rate];
}
+ (instancetype)timeWithHostTime:(uint64_t)t sampleTime:(AVAudioFramePosition)frame atRate:(double)rate {
  return [[self alloc] initWithHostTime:t sampleTime:frame atRate:rate];
}
- (instancetype)initWithHostTime:(uint64_t)t sampleTime:(AVAudioFramePosition)frame atRate:(double)rate {
  if ((self = [super init])) {
    _hostTime = t;
    _sampleTime = frame;
    _sampleRate = rate;
    _hostTimeValid = _sampleTimeValid = YES;
  }
  return self;
}
- (instancetype)initWithHostTime:(uint64_t)t {
  if ((self = [self initWithHostTime:t sampleTime:0 atRate:0])) _sampleTimeValid = NO;
  return self;
}
- (instancetype)initWithSampleTime:(AVAudioFramePosition)t atRate:(double)rate {
  if ((self = [self initWithHostTime:0 sampleTime:t atRate:rate])) _hostTimeValid = NO;
  return self;
}
- (AudioTimeStamp)audioTimeStamp {
  return (AudioTimeStamp){.mHostTime = _hostTime, .mSampleTime = _sampleTime,
                          .mFlags = (_hostTimeValid ? kAudioTimeStampHostTimeValid : 0) |
                                    (_sampleTimeValid ? kAudioTimeStampSampleTimeValid : 0)};
}
// The runner uses nanoseconds as host ticks (runtime/libc.c).
+ (uint64_t)hostTimeForSeconds:(NSTimeInterval)seconds { return seconds > 0 && seconds < (double)UINT64_MAX / 1e9 ? seconds * 1e9 : 0; }
+ (NSTimeInterval)secondsForHostTime:(uint64_t)t { return t * 1e-9; }
@end

@interface AVAudioNode ()
@property (readwrite, weak) AVAudioEngine *engine;
@property (nonatomic) NSMutableDictionary *_apxInputs, *_apxOutputs;
- (void)_apxRunning:(BOOL)running;
@end
@implementation AVAudioNode
- (instancetype)init {
  if ((self = [super init])) {
    self._apxInputs = [NSMutableDictionary dictionary];
    self._apxOutputs = [NSMutableDictionary dictionary];
  }
  return self;
}
- (void)reset {}
- (void)_apxRunning:(BOOL)running {}
- (NSUInteger)numberOfInputs { return 1; }
- (NSUInteger)numberOfOutputs { return 1; }
- (AVAudioFormat *)_apxDefault {
  AVAudioSession *session = AVAudioSession.sharedInstance;
  return [[AVAudioFormat alloc] initStandardFormatWithSampleRate:session.sampleRate channels:session.outputNumberOfChannels];
}
- (AVAudioFormat *)inputFormatForBus:(AVAudioNodeBus)bus { return self._apxInputs[@(bus)] ?: self._apxDefault; }
- (AVAudioFormat *)outputFormatForBus:(AVAudioNodeBus)bus { return self._apxOutputs[@(bus)] ?: self._apxDefault; }
- (AVAudioTime *)lastRenderTime {
  if (!self.engine.running) return nil;
  uint64_t now = mach_absolute_time();
  double rate = [self outputFormatForBus:0].sampleRate;
  return [AVAudioTime timeWithHostTime:now sampleTime:[AVAudioTime secondsForHostTime:now] * rate atRate:rate];
}
@end
@implementation AVAudioMixerNode
- (instancetype)init { if ((self = [super init])) _outputVolume = _volume = 1; return self; }
- (AVAudioNodeBus)nextAvailableInputBus {
  AVAudioNodeBus bus = 0;
  while (self._apxInputs[@(bus)]) ++bus;
  return bus;
}
- (NSUInteger)numberOfInputs { return self._apxInputs.count + 1; }
@end
@implementation AVAudioIONode
@end
@implementation AVAudioOutputNode
@end
@implementation AVAudioInputNode
- (instancetype)init { if ((self = [super init])) _volume = 1; return self; }
- (AVAudioFormat *)_apxDefault {
  // The session has no input channels. Do not offer a working microphone.
  apx_gap("AVAudioEngine: no audio input");
  return [AVAudioFormat new];
}
@end

@interface ApxAudioEdge : NSObject
@property AVAudioNode *source, *destination;
@property AVAudioNodeBus from, to;
@end
@implementation ApxAudioEdge
@end

@implementation AVAudioEngine {
  NSMutableSet *_nodes;
  NSMutableArray<ApxAudioEdge *> *_edges;
}
- (instancetype)init {
  if ((self = [super init])) {
    _edges = [NSMutableArray array];
    _nodes = [NSMutableSet set];
    [self attachNode:(_outputNode = [AVAudioOutputNode new])];
    [self attachNode:(_inputNode = [AVAudioInputNode new])];
    [self attachNode:(_mainMixerNode = [AVAudioMixerNode new])];
    [self connect:_mainMixerNode to:_outputNode format:nil];
  }
  return self;
}
- (NSSet *)attachedNodes { return [_nodes copy]; }
- (void)attachNode:(AVAudioNode *)node {
  if (node.engine && node.engine != self)
    [NSException raise:NSInvalidArgumentException format:@"Audio node belongs to another engine."];
  node.engine = self;
  [_nodes addObject:node];
}
- (void)detachNode:(AVAudioNode *)node {
  if (node.engine != self) return;
  [self disconnectNodeInput:node];
  [self disconnectNodeOutput:node];
  [node reset];
  [_nodes removeObject:node];
  node.engine = nil;
}
- (void)_apxDisconnect:(ApxAudioEdge *)edge {
  [edge.source._apxOutputs removeObjectForKey:@(edge.from)];
  [edge.destination._apxInputs removeObjectForKey:@(edge.to)];
  [_edges removeObject:edge];
}
- (void)disconnectNodeInput:(AVAudioNode *)node {
  for (ApxAudioEdge *edge in [_edges copy]) if (edge.destination == node) [self _apxDisconnect:edge];
}
- (void)disconnectNodeOutput:(AVAudioNode *)node {
  for (ApxAudioEdge *edge in [_edges copy]) if (edge.source == node) [self _apxDisconnect:edge];
}
- (void)connect:(AVAudioNode *)src to:(AVAudioNode *)dst format:(AVAudioFormat *)format {
  AVAudioNodeBus bus = [dst isKindOfClass:AVAudioMixerNode.class] ? [(AVAudioMixerNode *)dst nextAvailableInputBus] : 0;
  [self connect:src to:dst fromBus:0 toBus:bus format:format];
}
- (void)connect:(AVAudioNode *)src to:(AVAudioNode *)dst fromBus:(AVAudioNodeBus)a toBus:(AVAudioNodeBus)b
         format:(AVAudioFormat *)format {
  if (src.engine != self || dst.engine != self || src == dst)
    [NSException raise:NSInvalidArgumentException format:@"Audio connections require two attached nodes."];
  for (ApxAudioEdge *edge in [_edges copy])
    if ((edge.source == src && edge.from == a) || (edge.destination == dst && edge.to == b)) [self _apxDisconnect:edge];
  ApxAudioEdge *edge = [ApxAudioEdge new];
  edge.source = src;
  edge.destination = dst;
  edge.from = a;
  edge.to = b;
  [_edges addObject:edge];
  src._apxOutputs[@(a)] = dst._apxInputs[@(b)] = format ?: [src outputFormatForBus:a];
}
- (void)prepare {} // No device resources to allocate.
- (BOOL)startAndReturnError:(NSError **)error {
  apx_gap("AVAudioEngine: silent playback, no audio device or rendering");
  _running = YES;
  for (AVAudioNode *node in _nodes) [node _apxRunning:YES];
  return YES;
}
- (void)pause {
  _running = NO;
  for (AVAudioNode *node in _nodes) [node _apxRunning:NO];
}
- (void)reset { for (AVAudioNode *node in _nodes) [node reset]; }
- (void)stop { [self pause]; [self reset]; }
@end

@interface ApxAudioEvent : NSObject
@property AVAudioPCMBuffer *buffer;
@property double seconds;
@property BOOL loops;
@property (copy) AVAudioNodeCompletionHandler completion;
@end
@implementation ApxAudioEvent
@end

@implementation AVAudioPlayerNode {
  NSMutableArray<ApxAudioEvent *> *_events;
  NSUInteger _generation;
  double _deadline;
}
- (instancetype)init {
  if ((self = [super init])) {
    _volume = 1;
    _events = [NSMutableArray array];
  }
  return self;
}
- (NSUInteger)numberOfInputs { return 0; }
- (void)prepareWithFrameCount:(AVAudioFrameCount)frames {}
- (void)_apxSchedule {
  ApxAudioEvent *first = _events.firstObject;
  if (!first || !_playing || _deadline || !self.engine.running || first.loops) return;
  NSUInteger generation = ++_generation;
  _deadline = apx_now() + first.seconds;
  __weak AVAudioPlayerNode *weak = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, MIN(first.seconds, 9e9) * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{
    AVAudioPlayerNode *player = weak;
    if (!player) return;
    AVAudioNodeCompletionHandler done = nil;
    @synchronized (player) {
      if (generation != player->_generation) return;
      done = player->_events.firstObject.completion;
      [player->_events removeObjectAtIndex:0];
      player->_deadline = 0;
      [player _apxSchedule];
    }
    if (done) done();
  });
}
- (void)_apxRunning:(BOOL)running {
  @synchronized (self) {
    if (running) [self _apxSchedule];
    else if (_deadline) {
      _events.firstObject.seconds = MAX(0, _deadline - apx_now());
      _deadline = 0;
      ++_generation;
    }
  }
}
- (void)play { @synchronized (self) { _playing = YES; [self _apxSchedule]; } }
- (void)playAtTime:(AVAudioTime *)when {
  if (when) apx_gap("AVAudioPlayerNode: explicit start times are ignored");
  [self play];
}
- (void)pause { @synchronized (self) { _playing = NO; [self _apxRunning:NO]; } }
- (void)_apxClear {
  ++_generation;
  _deadline = 0;
  for (ApxAudioEvent *event in _events)
    if (event.completion) dispatch_async(dispatch_get_global_queue(0, 0), event.completion);
  [_events removeAllObjects];
}
- (void)stop { @synchronized (self) { _playing = NO; [self _apxClear]; } }
- (void)reset { [self stop]; }
- (void)scheduleBuffer:(AVAudioPCMBuffer *)buffer completionHandler:(AVAudioNodeCompletionHandler)done {
  [self scheduleBuffer:buffer atTime:nil options:0 completionHandler:done];
}
- (void)scheduleBuffer:(AVAudioPCMBuffer *)buffer atTime:(AVAudioTime *)when
               options:(AVAudioPlayerNodeBufferOptions)options completionHandler:(AVAudioNodeCompletionHandler)done {
  if (when) apx_gap("AVAudioPlayerNode: explicit buffer times are ignored");
  if (options & AVAudioPlayerNodeBufferInterruptsAtLoop) apx_gap("AVAudioPlayerNode: loops interrupted immediately");
  @synchronized (self) {
    if (options & (AVAudioPlayerNodeBufferInterrupts | AVAudioPlayerNodeBufferInterruptsAtLoop)) [self _apxClear];
    ApxAudioEvent *event = [ApxAudioEvent new];
    event.buffer = buffer;
    event.seconds = buffer.frameLength / buffer.format.sampleRate;
    event.loops = (options & AVAudioPlayerNodeBufferLoops) != 0;
    event.completion = done;
    [_events addObject:event];
    [self _apxSchedule];
  }
}
- (void)scheduleBuffer:(AVAudioPCMBuffer *)buffer completionCallbackType:(AVAudioPlayerNodeCompletionCallbackType)type
     completionHandler:(AVAudioPlayerNodeCompletionHandler)done {
  [self scheduleBuffer:buffer atTime:nil options:0 completionCallbackType:type completionHandler:done];
}
- (void)scheduleBuffer:(AVAudioPCMBuffer *)buffer atTime:(AVAudioTime *)when options:(AVAudioPlayerNodeBufferOptions)options
completionCallbackType:(AVAudioPlayerNodeCompletionCallbackType)type completionHandler:(AVAudioPlayerNodeCompletionHandler)done {
  [self scheduleBuffer:buffer atTime:when options:options completionHandler:^{ if (done) done(type); }];
}
- (void)scheduleSegment:(AVAudioFile *)file startingFrame:(AVAudioFramePosition)start frameCount:(AVAudioFrameCount)frames atTime:(AVAudioTime *)when
      completionHandler:(AVAudioNodeCompletionHandler)done {
  if (!file || start < 0) [NSException raise:NSInvalidArgumentException format:@"A segment needs a file and a frame in it."];
  if (when) apx_gap("AVAudioPlayerNode: explicit buffer times are ignored");
  @synchronized (self) {  // it is not heard, so only how long it is counts
    ApxAudioEvent *event = [ApxAudioEvent new];
    event.seconds = MAX(0, MIN(frames, file.length - start)) / file.processingFormat.sampleRate;
    event.completion = done;
    [_events addObject:event];
    [self _apxSchedule];
  }
}
- (void)scheduleSegment:(AVAudioFile *)file startingFrame:(AVAudioFramePosition)start frameCount:(AVAudioFrameCount)frames atTime:(AVAudioTime *)when
 completionCallbackType:(AVAudioPlayerNodeCompletionCallbackType)type completionHandler:(AVAudioPlayerNodeCompletionHandler)done {
  [self scheduleSegment:file startingFrame:start frameCount:frames atTime:when completionHandler:^{ if (done) done(type); }];
}
- (void)scheduleFile:(AVAudioFile *)file atTime:(AVAudioTime *)when completionHandler:(AVAudioNodeCompletionHandler)done {
  [self scheduleSegment:file startingFrame:0 frameCount:(AVAudioFrameCount)MIN(file.length, UINT32_MAX) atTime:when completionHandler:done];
}
- (void)scheduleFile:(AVAudioFile *)file atTime:(AVAudioTime *)when completionCallbackType:(AVAudioPlayerNodeCompletionCallbackType)type
   completionHandler:(AVAudioPlayerNodeCompletionHandler)done {
  [self scheduleFile:file atTime:when completionHandler:^{ if (done) done(type); }];
}
@end
