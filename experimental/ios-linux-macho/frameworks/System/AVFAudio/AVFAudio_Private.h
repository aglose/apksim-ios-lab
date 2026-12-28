#ifndef APX_AVFAUDIO_PRIVATE_H
#define APX_AVFAUDIO_PRIVATE_H
#import <AVFAudio/AVFAudio.h>
#import "ApxSystem_Private.h"
#include "Mix.h"
#include "Signal.h"
@interface AVAudioPCMBuffer ()
- (void)_apxFull;  // the mutable list tells of all the room again, after somebody wrote into it how much is there
@end

// ---- How the engine renders ----
// Sound is asked for from behind: the output asks what is connected to it, and so on to the players. Between the nodes it is floats, a plane for
// each channel. A node counts the frames that it gave, in the rate of its output. Everything that changes a graph, a player's list or what a node
// holds takes ApxAudioLock; blocks of the app's are called without it, but for those that render.
typedef struct {
  double rate;
  UInt32 channels;  // 0: there is no such sound
} ApxShape;
enum { APX_AUDIO_MOST = 4096 };  // frames in one go
typedef void (^ApxAudioGive)(UInt32 frames, float *const *to);  // always as many as were asked for

void ApxAudioLock(void);  // may be taken again by the thread that has it
void ApxAudioUnlock(void);
void ApxAudioCall(void (^block)(void));  // later, one after the other, on a thread that is not the one that renders
ApxShape ApxShapeOf(AVAudioFormat *format);
float **ApxPlanesNew(UInt32 channels, UInt32 frames);  // silent; free() frees all
BOOL ApxPlanesLoad(float *const *to, UInt32 at, const AudioBufferList *from, UInt32 first, UInt32 frames, const AudioStreamBasicDescription *a);  // NO: it does not fit
BOOL ApxPlanesStore(const AudioBufferList *to, const AudioStreamBasicDescription *a, float *const *from, UInt32 first, UInt32 frames);

// From one rate and number of channels to another, and faster or slower on the way.
@interface ApxAudioFeed : NSObject
- (void)give:(UInt32)frames to:(float *const *)to shape:(ApxShape)shape from:(ApxShape)from speed:(double)speed source:(ApxAudioGive)source;
- (void)reset;
@end

@interface ApxAudioEdge : NSObject {
 @package
  __weak AVAudioNode *_source, *_destination;  // the engine holds them
  AVAudioNodeBus _from, _to;
  AVAudioMixingDestination *_mixing;  // when the app asked for it
}
- (void)give:(UInt32)frames to:(float *const *)to shape:(ApxShape)shape;
- (void)reset;
@end

@interface AVAudioNode () {
 @package
  NSMutableDictionary<NSNumber *, AVAudioFormat *> *_formats;  // of its outputs, as connections and taps have set them
  NSMutableArray<ApxAudioEdge *> *_in, *_out;
  int64_t _at;          // the frame that is rendered next
  int64_t _lastFrame;   // of the last cycle's beginning, and when that was
  uint64_t _lastHost, _cycle;
  double _volume, _pan;
}
@property (readwrite, weak) AVAudioEngine *engine;
- (ApxShape)_apxShape;                                      // of its output
- (void)_apxRender:(UInt32)frames to:(float *const *)to;    // what a kind of node does; `to` is silent before
- (void)_apxGive:(UInt32)frames to:(float *const *)to;      // the same with its time and its tap
- (void)_apxInput:(UInt32)frames to:(float *const *)to;     // what comes in on bus 0, in the shape of its output
- (void)_apxStopped;                                        // the engine
- (ApxAudioEdge *)_apxEdgeInto:(AVAudioNodeBus)bus;
- (double)_apxHostFrames:(uint64_t)host;                    // from the frame that is rendered next until that time
@end
@interface AVAudioMixingDestination ()
- (instancetype)_initApxWithEdge:(ApxAudioEdge *)edge source:(AVAudioNode *)source __attribute__((objc_method_family(init)));
@end
@interface AVAudioEngine () {
 @package
  uint64_t _cycle;    // counts what was rendered in one go
  uint64_t _host;     // when it is heard
  BOOL _dry;          // the input node had less than was asked for
}
- (ApxShape)_apxHardware;  // of the output, also when that is rendered by hand
@end

// Volume and pan of what is connected to a mixer.
#define APX_MIXING \
  - (float)volume { return (float)_volume; } \
  - (void)setVolume:(float)v { [self _apxVolume:v pan:_pan]; } \
  - (float)pan { return (float)_pan; } \
  - (void)setPan:(float)v { [self _apxVolume:_volume pan:MAX(-1, MIN(1, v))]; } \
  - (AVAudioMixingDestination *)destinationForMixer:(AVAudioNode *)mixer bus:(AVAudioNodeBus)bus { return [self _apxDestination:mixer bus:bus]; }
@interface AVAudioNode (ApxMixing)
- (void)_apxVolume:(double)volume pan:(double)pan;
- (AVAudioMixingDestination *)_apxDestination:(AVAudioNode *)mixer bus:(AVAudioNodeBus)bus;
@end
#endif
