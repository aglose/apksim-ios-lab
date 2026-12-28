// Instruments made of recorded sounds, and what plays them: SoundFont 2 files (E-mu's "SoundFont Technical Specification 2.04"), sounds of the app's, and
// simple tones that are made here for when an app has neither.
#ifndef APX_SYNTH_H
#define APX_SYNTH_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
  const uint8_t *shorts;       // samples of 16 bits, little-endian; or
  const float *floats;
  int64_t count;               // of the frames that may be read
  int stride;                  // from one frame to the next, in samples
  int64_t from, to, loopFrom, loopTo;  // the frame behind the last one
  int loop;                    // 0: none; 1: always; 2: until the key is let go
  double rate;
  double root;                 // the key that plays it as it was recorded
  double cents, scale;         // scale: cents from one key to the next
  int lowKey, highKey, lowVelocity, highVelocity;
  int key, velocity;           // that every key plays, or -1
  double pan;                  // -1 to 1
  double decibels;             // quieter by so much
  double delay, attack, hold, decay, release;  // seconds
  double sustain;              // decibels down
  double cutoff;               // Hz of a low-pass filter; 0: none
  int group;                   // one of these ends the others that sound; 0: none
} ApxZone;
typedef struct {
  ApxZone *zones;
  int count;
  void *own;                   // memory that belongs to it, or NULL
} ApxInstrument;
void ApxInstrumentEnd(ApxInstrument *i);

// ---- Where they come from. false: there is none, or no memory; then `out` holds nothing ----
enum { APX_BANK_FINE, APX_BANK_NONE, APX_BANK_BAD };  // NONE: the file has no such instrument
int ApxSoundFontRead(const uint8_t *file, size_t size, int bank, int program, ApxInstrument *out);  // the file has to stay
int ApxSoundFontCount(const uint8_t *file, size_t size);     // its presets; -1: it is no SoundFont
bool ApxToneMake(int program, bool drums, ApxInstrument *out);  // the kinds of General MIDI, roughly
// What a WAVE file's `inst` and `smpl` chunks say about its place on a keyboard. Fields that it does not say stay as they are.
bool ApxWavePlace(const uint8_t *file, size_t size, ApxZone *z);  // false: nothing

// ---- Playing. One thread at a time ----
enum { APX_VOICES = 64 };
typedef struct {
  const ApxZone *zone;         // NULL: it is free
  int channel, key;
  bool held, down;             // the key; and the pedal
  double at, step;             // frames
  double phase;                // seconds in this part of the envelope
  int part;                    // 0 delay, 1 attack, 2 hold, 3 decay and sustain, 4 release
  double level, from;          // of the envelope, and where the release began
  double gain;
  double b0, b1, b2, a1, a2, x1, x2, y1, y2;  // the filter
  bool filters;
  uint32_t age;
} ApxVoice;
typedef struct {
  const ApxInstrument *instrument;
  double volume, expression, pan, bend, range;  // 0 to 1; -1 to 1; bend -1 to 1, times so many semitones
  int parameter;               // RPN that data entry sets, or -1
  bool pedal;
} ApxChannel;
typedef struct {
  ApxVoice voices[APX_VOICES];
  ApxChannel channels[16];
  double rate;
  double tuning;               // cents
  uint32_t age;
} ApxSynth;
void ApxSynthBegin(ApxSynth *s, double rate);
void ApxSynthNote(ApxSynth *s, int channel, int key, int velocity);  // velocity 0: the key is let go
void ApxSynthControl(ApxSynth *s, int channel, int controller, int value);
void ApxSynthBend(ApxSynth *s, int channel, int value);              // 0 to 16383, 8192: none
void ApxSynthQuiet(ApxSynth *s);                                     // at once
void ApxSynthForget(ApxSynth *s, const ApxInstrument *i);            // before it goes away
void ApxSynthRun(ApxSynth *s, float *left, float *right, uint32_t frames);  // adds to what is there
#endif
