#ifndef APX_AVFAUDIO_PRIVATE_H
#define APX_AVFAUDIO_PRIVATE_H
#import <AVFAudio/AVFAudio.h>
#import "ApxSystem_Private.h"
@interface AVAudioPCMBuffer ()
- (void)_apxFull;  // the mutable list tells of all the room again, after somebody wrote into it how much is there
@end
#endif
