#include <AudioToolbox/AudioToolbox.h>
#include "apx.h"

AudioComponent AudioComponentFindNext(AudioComponent after, const AudioComponentDescription *wanted) {
  apx_gap("AudioToolbox: audio units");
  return NULL;
}
// Nothing below gets anything that AudioComponentFindNext or AudioConverterNew gave out.
OSStatus AudioComponentInstanceNew(AudioComponent component, AudioComponentInstance *out) {
  if (out) *out = NULL;
  return kAudio_ParamError;
}
OSStatus AudioComponentInstanceDispose(AudioComponentInstance u) { return kAudio_ParamError; }
OSStatus AudioUnitInitialize(AudioUnit u) { return kAudio_ParamError; }
OSStatus AudioUnitUninitialize(AudioUnit u) { return kAudio_ParamError; }
OSStatus AudioUnitGetProperty(AudioUnit u, AudioUnitPropertyID id, AudioUnitScope scope, AudioUnitElement element, void *data, UInt32 *size) { return kAudio_ParamError; }
OSStatus AudioUnitSetProperty(AudioUnit u, AudioUnitPropertyID id, AudioUnitScope scope, AudioUnitElement element, const void *data, UInt32 size) { return kAudio_ParamError; }
OSStatus AudioUnitRender(AudioUnit u, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *time, UInt32 bus, UInt32 frames, AudioBufferList *data) { return kAudio_ParamError; }
OSStatus AudioOutputUnitStart(AudioUnit u) { return kAudio_ParamError; }
OSStatus AudioOutputUnitStop(AudioUnit u) { return kAudio_ParamError; }

OSStatus AudioConverterNew(const AudioStreamBasicDescription *from, const AudioStreamBasicDescription *to, AudioConverterRef *out) {
  apx_gap("AudioToolbox: AudioConverterNew (AVAudioConverter converts PCM)");
  if (out) *out = NULL;
  return kAudioConverterErr_FormatNotSupported;
}
OSStatus AudioConverterDispose(AudioConverterRef c) { return kAudio_ParamError; }
OSStatus AudioConverterReset(AudioConverterRef c) { return kAudio_ParamError; }
OSStatus AudioConverterGetPropertyInfo(AudioConverterRef c, AudioConverterPropertyID id, UInt32 *size, Boolean *writable) { return kAudio_ParamError; }
OSStatus AudioConverterGetProperty(AudioConverterRef c, AudioConverterPropertyID id, UInt32 *size, void *data) { return kAudio_ParamError; }
OSStatus AudioConverterSetProperty(AudioConverterRef c, AudioConverterPropertyID id, UInt32 size, const void *data) { return kAudio_ParamError; }
OSStatus AudioConverterFillComplexBuffer(AudioConverterRef c, AudioConverterComplexInputDataProc input, void *context, UInt32 *packets, AudioBufferList *out,
                                         AudioStreamPacketDescription *descriptions) {
  if (packets) *packets = 0;
  return kAudio_ParamError;
}
OSStatus AudioFormatGetPropertyInfo(AudioFormatPropertyID id, UInt32 size, const void *specifier, UInt32 *out) {
  apx_gap("AudioToolbox: AudioFormatGetProperty");
  return kAudioFormatUnsupportedPropertyError;
}
OSStatus AudioFormatGetProperty(AudioFormatPropertyID id, UInt32 size, const void *specifier, UInt32 *outSize, void *out) {
  apx_gap("AudioToolbox: AudioFormatGetProperty");
  return kAudioFormatUnsupportedPropertyError;
}
