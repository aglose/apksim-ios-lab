#ifndef APX_COREAUDIOTYPES_H
#define APX_COREAUDIOTYPES_H
#include <CoreFoundation/CoreFoundation.h>
typedef UInt32 AudioFormatID;
typedef UInt32 AudioFormatFlags;
typedef struct AudioStreamBasicDescription {
  Float64 mSampleRate;
  AudioFormatID mFormatID;
  AudioFormatFlags mFormatFlags;
  UInt32 mBytesPerPacket;
  UInt32 mFramesPerPacket;
  UInt32 mBytesPerFrame;
  UInt32 mChannelsPerFrame;
  UInt32 mBitsPerChannel;
  UInt32 mReserved;
} AudioStreamBasicDescription;
enum {
  kAudioFormatLinearPCM = 'lpcm',
  kAudioFormatAppleIMA4 = 'ima4',
  kAudioFormatMPEG4AAC = 'aac ',
  kAudioFormatULaw = 'ulaw',
  kAudioFormatALaw = 'alaw',
  kAudioFormatMPEGLayer3 = '.mp3',
  kAudioFormatAppleLossless = 'alac',
};
enum {
  kAudioFormatFlagIsFloat = 1u << 0,
  kAudioFormatFlagIsBigEndian = 1u << 1,
  kAudioFormatFlagIsSignedInteger = 1u << 2,
  kAudioFormatFlagIsPacked = 1u << 3,
};
enum {
  kAudio_ParamError = -50,
  kAudio_FileNotFoundError = -43,
  kAudio_MemFullError = -108,
};
#endif
