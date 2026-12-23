// What a sound file says about itself; nothing decodes the samples.
#import <CoreAudioTypes/CoreAudioTypes.h>
#import <Foundation/Foundation.h>
typedef struct {
  double seconds, rate;
  UInt32 format;  // kAudioFormat...
  int channels, bits, bitRate;
  BOOL bigEndian, isFloat;
} ApxAudioInfo;
OSStatus ApxAudioRead(NSData *file, ApxAudioInfo *info);  // 0, or the error that AudioFile functions give
