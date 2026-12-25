// What a sound file says about itself; nothing decodes the samples.
#import <CoreAudioTypes/CoreAudioTypes.h>
#import <Foundation/Foundation.h>
#include "MediaFile.h"
typedef struct {
  double seconds, rate;
  UInt32 format;  // kAudioFormat...
  int channels, bits, bitRate;
  double bytes;   // of the sound
  BOOL bigEndian, isFloat;
} ApxAudioInfo;
OSStatus ApxAudioRead(NSData *file, ApxAudioInfo *info);  // 0, or the error that AudioFile functions give
UInt32 ApxAudioFormatOf(const ApxMediaTrack *t);  // kAudioFormat... of a sound track, or its own code for what has none
