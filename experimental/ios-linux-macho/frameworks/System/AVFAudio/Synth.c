#include "Synth.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

void ApxInstrumentEnd(ApxInstrument *i) {
  free(i->zones);
  free(i->own);
  memset(i, 0, sizeof *i);
}

// ---- SoundFont 2 ----
static uint32_t small(const uint8_t *p, int n) {
  uint32_t v = 0;
  for (int i = n; i--;) v = v << 8 | p[i];
  return v;
}
typedef struct { const uint8_t *at; uint32_t count; } Table;
typedef struct { const uint8_t *samples; int64_t frames; Table phdr, pbag, pgen, inst, ibag, igen, shdr; } Font;
static Table tableOf(const uint8_t *p, uint32_t size, uint32_t each) { return (Table){p, size / each}; }
static bool openFont(const uint8_t *p, size_t size, Font *f) {
  memset(f, 0, sizeof *f);
  if (size < 12 || memcmp(p, "RIFF", 4) || memcmp(p + 8, "sfbk", 4)) return false;
  size_t end = small(p + 4, 4);
  end = end > size - 8 ? size : end + 8;
  for (size_t at = 12; at + 12 <= end;) {
    uint32_t n = small(p + at + 4, 4);
    if (n > end - at - 8) n = (uint32_t)(end - at - 8);
    if (n >= 4 && !memcmp(p + at, "LIST", 4)) {
      size_t stop = at + 8 + n;
      for (size_t c = at + 12; c + 8 <= stop;) {
        uint32_t m = small(p + c + 4, 4);
        const uint8_t *body = p + c + 8;
        if (m > stop - c - 8) m = (uint32_t)(stop - c - 8);
#define TABLE(name, each) if (!memcmp(p + c, #name, 4)) f->name = tableOf(body, m, each);
        TABLE(phdr, 38) TABLE(pbag, 4) TABLE(pgen, 4) TABLE(inst, 22) TABLE(ibag, 4) TABLE(igen, 4) TABLE(shdr, 46)
        if (!memcmp(p + c, "smpl", 4)) f->samples = body, f->frames = m / 2;
        c += 8 + (size_t)m + (m & 1);
      }
    }
    at += 8 + (size_t)n + (n & 1);
  }
  return f->samples && f->phdr.count > 1 && f->pbag.count > 1 && f->pgen.count && f->inst.count > 1 && f->ibag.count > 1 && f->igen.count && f->shdr.count > 1;
}
int ApxSoundFontCount(const uint8_t *file, size_t size) {
  Font f;
  return openFont(file, size, &f) ? (int)(f.phdr.count - 1) : -1;
}
enum { GENERATORS = 61, MOST_ZONES = 4096 };
typedef struct { int16_t value[GENERATORS]; bool set[GENERATORS]; } Zone;
static void readZone(Zone *z, const Table *gens, uint32_t from, uint32_t to) {
  for (uint32_t i = from; i < to && i < gens->count; i++) {
    uint32_t kind = small(gens->at + 4 * i, 2);
    if (kind >= GENERATORS) continue;
    z->value[kind] = (int16_t)small(gens->at + 4 * i + 2, 2);
    z->set[kind] = true;
  }
}
static double secondsOf(int timecents) { return timecents <= -12000 ? 0 : fmin(100, exp2(timecents / 1200.0)); }
static bool addZone(ApxInstrument *out, const Font *f, const Zone *inside, const Zone *outside, const uint8_t *s) {
  int v[GENERATORS];
  static const struct { uint8_t kind; int16_t value; } usual[] = {
    {8, 13500}, {21, -12000}, {23, -12000}, {25, -12000}, {26, -12000}, {27, -12000}, {28, -12000}, {30, -12000}, {33, -12000}, {34, -12000}, {35, -12000},
    {36, -12000}, {38, -12000}, {43, 0x7f00}, {44, 0x7f00}, {46, -1}, {47, -1}, {56, 100}, {58, -1}};
  memset(v, 0, sizeof v);
  for (size_t i = 0; i < sizeof usual / sizeof *usual; i++) v[usual[i].kind] = usual[i].value;
  for (int g = 0; g < GENERATORS; g++) {
    if (inside->set[g]) v[g] = inside->value[g];
    // A preset only adds to what an instrument says, and says nothing about its samples.
    if (outside->set[g] && g > 4 && g != 12 && g != 41 && g != 43 && g != 44 && g != 45 && g != 46 && g != 47 && g != 50 && g < 53 && g != 54) v[g] += outside->value[g];
  }
  if (outside->set[56]) v[56] += outside->value[56];
  int low = v[43] & 0xff, high = v[43] >> 8 & 0xff, soft = v[44] & 0xff, loud = v[44] >> 8 & 0xff;
  if (outside->set[43]) low = low > (outside->value[43] & 0xff) ? low : outside->value[43] & 0xff, high = high < (outside->value[43] >> 8 & 0xff) ? high : outside->value[43] >> 8 & 0xff;
  if (outside->set[44]) soft = soft > (outside->value[44] & 0xff) ? soft : outside->value[44] & 0xff, loud = loud < (outside->value[44] >> 8 & 0xff) ? loud : outside->value[44] >> 8 & 0xff;
  if (low > high || soft > loud) return true;
  uint32_t type = small(s + 44, 2);
  if (type & 0x8000) return true;  // in the memory of a sound card
  ApxZone z = {.shorts = f->samples, .count = f->frames, .stride = 1, .lowKey = low, .highKey = high, .lowVelocity = soft, .highVelocity = loud};
  z.from = (int64_t)small(s + 20, 4) + v[0] + 32768LL * v[4];
  z.to = (int64_t)small(s + 24, 4) + v[1] + 32768LL * v[12];
  z.loopFrom = (int64_t)small(s + 28, 4) + v[2] + 32768LL * v[45];
  z.loopTo = (int64_t)small(s + 32, 4) + v[3] + 32768LL * v[50];
  z.rate = small(s + 36, 4);
  if (z.from < 0 || z.to > z.count || z.from >= z.to || !(z.rate >= 400 && z.rate <= 200000)) return true;
  z.loop = (v[54] & 3) == 1 ? 1 : (v[54] & 3) == 3 ? 2 : 0;
  if (z.loopFrom < z.from || z.loopTo > z.to || z.loopTo <= z.loopFrom) z.loop = 0;
  int key = s[40];
  z.root = v[58] >= 0 && v[58] < 128 ? v[58] : key < 128 ? key : 60;
  z.cents = 100.0 * v[51] + v[52] + (int8_t)s[41];
  z.scale = v[56];
  z.key = v[46] >= 0 && v[46] < 128 ? v[46] : -1;
  z.velocity = v[47] >= 0 && v[47] < 128 ? v[47] : -1;
  z.pan = fmax(-1, fmin(1, v[17] / 500.0));
  z.decibels = fmax(0, fmin(144, v[48] / 10.0));
  z.delay = secondsOf(v[33]);
  z.attack = secondsOf(v[34]);
  z.hold = secondsOf(v[35]);
  z.decay = secondsOf(v[36]);
  z.release = secondsOf(v[38]);
  z.sustain = fmax(0, fmin(144, v[37] / 10.0));
  z.cutoff = v[8] >= 13500 ? 0 : 8.176 * exp2(fmax(1500, v[8]) / 1200.0);
  z.group = v[57];
  if (out->count == MOST_ZONES) return true;
  if (!(out->count & (out->count - 1))) {
    ApxZone *all = realloc(out->zones, (size_t)(out->count ? out->count * 2 : 1) * sizeof *all);
    if (!all) return false;
    out->zones = all;
  }
  out->zones[out->count++] = z;
  return true;
}
int ApxSoundFontRead(const uint8_t *file, size_t size, int bank, int program, ApxInstrument *out) {
  memset(out, 0, sizeof *out);
  Font f;
  if (!openFont(file, size, &f)) return APX_BANK_BAD;
  uint32_t preset = 0;
  while (preset + 1 < f.phdr.count && ((int)small(f.phdr.at + 38 * preset + 20, 2) != program || (int)small(f.phdr.at + 38 * preset + 22, 2) != bank)) preset++;
  if (preset + 1 >= f.phdr.count) return APX_BANK_NONE;
  uint32_t first = small(f.phdr.at + 38 * preset + 24, 2), last = small(f.phdr.at + 38 * (preset + 1) + 24, 2);
  Zone wide = {0};
  int work = 1 << 20;  // generators that are looked at: a damaged file may name the same ones again and again
  for (uint32_t p = first; p < last && p + 1 < f.pbag.count; p++) {
    Zone outside = wide;
    uint32_t a = small(f.pbag.at + 4 * p, 2), b = small(f.pbag.at + 4 * (p + 1), 2);
    readZone(&outside, &f.pgen, a, b);
    if ((work -= (int)(b > a ? b - a : 0) + 1) < 0) break;
    if (!outside.set[41]) {
      if (p == first) wide = outside;
      continue;
    }
    uint32_t which = (uint16_t)outside.value[41];
    if (which + 1 >= f.inst.count) continue;
    uint32_t from = small(f.inst.at + 22 * which + 20, 2), to = small(f.inst.at + 22 * (which + 1) + 20, 2);
    Zone all = {0};
    for (uint32_t i = from; i < to && i + 1 < f.ibag.count; i++) {
      Zone inside = all;
      uint32_t c = small(f.ibag.at + 4 * i, 2), d = small(f.ibag.at + 4 * (i + 1), 2);
      readZone(&inside, &f.igen, c, d);
      if ((work -= (int)(d > c ? d - c : 0) + 1) < 0) break;
      if (!inside.set[53]) {
        if (i == from) all = inside;
        continue;
      }
      uint32_t sample = (uint16_t)inside.value[53];
      if (sample + 1 >= f.shdr.count) continue;
      if (!addZone(out, &f, &inside, &outside, f.shdr.at + 46 * sample)) {
        ApxInstrumentEnd(out);
        return APX_BANK_BAD;
      }
    }
  }
  if (out->count) return APX_BANK_FINE;
  ApxInstrumentEnd(out);
  return APX_BANK_NONE;
}

// ---- WAVE files: `smpl` and `inst` of the "Multimedia Programming Interface and Data Specifications" ----
bool ApxWavePlace(const uint8_t *p, size_t size, ApxZone *z) {
  bool said = false;
  if (size < 12 || memcmp(p, "RIFF", 4) || memcmp(p + 8, "WAVE", 4)) return false;
  for (size_t at = 12; at + 8 <= size;) {
    size_t n = small(p + at + 4, 4);
    const uint8_t *b = p + at + 8;
    if (n > size - at - 8) n = size - at - 8;
    if (!memcmp(p + at, "inst", 4) && n >= 7 && b[0] < 128 && b[3] <= b[4] && b[4] < 128 && b[5] <= b[6] && b[6] < 128) {
      z->root = b[0];
      z->cents = (int8_t)b[1];
      z->decibels = -(double)(int8_t)b[2];
      z->lowKey = b[3];
      z->highKey = b[4];
      z->lowVelocity = b[5];
      z->highVelocity = b[6];
      said = true;
    } else if (!memcmp(p + at, "smpl", 4) && n >= 36 && small(b + 12, 4) < 128) {
      z->root = small(b + 12, 4) + small(b + 16, 4) / 4294967296.0;
      said = true;
      if (small(b + 28, 4) && n >= 60 && !small(b + 40, 4)) {  // forwards; the last frame that it names is played
        z->loop = 1;
        z->loopFrom = small(b + 44, 4);
        z->loopTo = (int64_t)small(b + 48, 4) + 1;
      }
    }
    at += 8 + n + (n & 1);
  }
  return said;
}

// ---- Tones that are made here ----
enum { WAVE = 1024, NOISE = 32768 };
// What an instrument of a family of eight sounds like: how strong its harmonics are, and how it begins and ends.
static const struct { float harmonics[8]; float attack, decay, sustain, release; } families[16] = {
  {{1, .5f, .3f, .2f, .12f, .08f, .05f, .03f}, .002f, 6, 100, .3f},      // pianos
  {{1, 0, 0, .4f, 0, 0, .1f, 0}, .001f, 3, 100, .5f},                    // chromatic percussion
  {{1, .8f, .6f, .4f, 0, .3f, 0, .3f}, .01f, 1, 0, .08f},                // organs
  {{1, .6f, .4f, .3f, .2f, .12f, .08f, .05f}, .002f, 5, 100, .2f},       // guitars
  {{1, .7f, .3f, .15f, .08f, 0, 0, 0}, .004f, 5, 100, .15f},             // basses
  {{1, .5f, .4f, .3f, .22f, .16f, .12f, .1f}, .08f, 1, 3, .25f},         // strings
  {{1, .5f, .35f, .25f, .15f, .1f, .08f, .05f}, .1f, 1, 3, .35f},        // ensembles
  {{1, .8f, .7f, .5f, .4f, .3f, .2f, .15f}, .03f, .5f, 3, .12f},         // brass
  {{1, .1f, .6f, .1f, .35f, .05f, .2f, .05f}, .03f, .5f, 2, .1f},        // reeds
  {{1, .2f, .08f, .03f, 0, 0, 0, 0}, .04f, .5f, 1, .12f},                // pipes
  {{1, .5f, .33f, .25f, .2f, .17f, .14f, .125f}, .005f, .5f, 2, .1f},    // leads
  {{1, .4f, .3f, .2f, .1f, .08f, .05f, .03f}, .3f, 1, 2, .8f},           // pads
  {{1, .3f, .3f, .1f, .2f, 0, .1f, 0}, .1f, 2, 8, .8f},                  // effects
  {{1, .6f, .4f, .4f, .2f, .2f, .1f, .1f}, .002f, 4, 100, .2f},          // plucked, of other countries
  {{1, 0, .3f, 0, 0, .2f, 0, 0}, .001f, 1.5f, 100, .2f},                 // percussive
  {{1, .3f, .2f, .1f, 0, 0, 0, 0}, .05f, 2, 12, .4f},                    // noises
};
static ApxZone toneZone(const float *wave, int64_t frames, double rate, double root) {
  return (ApxZone){.floats = wave, .count = frames, .stride = 1, .to = frames, .loopTo = frames, .loop = 1, .rate = rate, .root = root, .scale = 100, .highKey = 127, .highVelocity = 127,
                   .key = -1, .velocity = -1};
}
bool ApxToneMake(int program, bool drums, ApxInstrument *out) {
  memset(out, 0, sizeof *out);
  // One cycle of a wave for keys that are low enough for so many harmonics.
  static const struct { int harmonics, last; } steps[4] = {{8, 84}, {4, 96}, {2, 108}, {1, 127}};
  size_t frames = WAVE * 4 + (drums ? NOISE : 0);
  float *wave = calloc(frames, sizeof *wave);
  out->zones = calloc(drums ? 128 : 4, sizeof *out->zones);
  out->own = wave;
  if (!wave || !out->zones) return ApxInstrumentEnd(out), false;
  int family = program >= 0 && program < 128 ? program / 8 : 0;
  double all = 0;
  for (int h = 0; h < 8; h++) all += families[family].harmonics[h];
  for (int s = 0; s < 4; s++)
    for (int i = 0; i < WAVE; i++) {
      double v = 0;
      for (int h = 0; h < (drums ? 1 : steps[s].harmonics); h++) v += families[family].harmonics[h] * sin(2 * M_PI * (h + 1) * i / WAVE);
      wave[WAVE * s + i] = (float)(v / (drums ? 1 : all) * 0.5);
    }
  if (!drums) {
    for (int s = 0; s < 4; s++) {
      ApxZone z = toneZone(wave + WAVE * s, WAVE, 440.0 * WAVE, 69);
      z.lowKey = s ? steps[s - 1].last + 1 : 0;
      z.highKey = steps[s].last;
      z.attack = families[family].attack;
      z.decay = families[family].decay;
      z.sustain = families[family].sustain;
      z.release = families[family].release;
      out->zones[out->count++] = z;
    }
    return true;
  }
  uint32_t chance = 1;
  for (int i = 0; i < NOISE; i++) {
    chance = chance * 1664525 + 1013904223;
    wave[WAVE * 4 + i] = (float)((int32_t)chance / 2147483648.0 * 0.35);
  }
  for (int key = 0; key < 128; key++) {
    bool kick = key == 35 || key == 36, tom = key == 41 || key == 43 || key == 45 || key == 47 || key == 48 || key == 50, long_ = key == 49 || key == 51 || key == 52 || key == 55 || key == 57 || key == 59;
    bool tuned = kick || tom || key > 59;
    double pitch = kick ? 55 : tom ? 80 * exp2((key - 41) / 12.0) : 220 * exp2((key - 60) / 24.0);
    ApxZone z = tuned ? toneZone(wave, WAVE, pitch * WAVE, key) : toneZone(wave + WAVE * 4, NOISE, long_ || key == 42 || key == 44 || key == 46 ? 44100 : 22050, key);
    z.lowKey = z.highKey = key;
    z.scale = 0;
    z.attack = 0.001;
    // An envelope falls by 100 dB in this time.
    z.decay = kick ? 1 : tom ? 1.5 : long_ ? 4 : key == 46 ? 1.5 : key == 42 || key == 44 ? 0.2 : 0.7;
    z.sustain = 100;
    z.release = z.decay;
    z.group = key == 42 || key == 44 || key == 46 ? 1 : 0;  // a hi-hat is open or closed
    out->zones[out->count++] = z;
  }
  return true;
}

// ---- Playing ----
static void channelReset(ApxChannel *c) {
  c->expression = 1;
  c->bend = 0;
  c->parameter = -1;
  c->pedal = false;
}
void ApxSynthBegin(ApxSynth *s, double rate) {
  memset(s, 0, sizeof *s);
  s->rate = rate;
  for (int i = 0; i < 16; i++) {
    channelReset(s->channels + i);
    s->channels[i].volume = 100 / 127.0;
    s->channels[i].range = 2;
  }
}
static double stepOf(const ApxSynth *s, const ApxVoice *v) {
  const ApxZone *z = v->zone;
  const ApxChannel *c = s->channels + v->channel;
  double cents = ((z->key >= 0 ? z->key : v->key) - z->root) * z->scale + z->cents + s->tuning + 100 * c->bend * c->range;
  return fmin(64, z->rate / s->rate * exp2(cents / 1200));
}
static void letGo(ApxVoice *v) {
  if (v->part == 4) return;
  v->part = 4;
  v->phase = 0;
  v->from = v->level;
}
static void start(ApxSynth *s, const ApxZone *z, int channel, int key, int velocity) {
  ApxVoice *v = s->voices;
  for (int i = 0; i < APX_VOICES; i++) {
    ApxVoice *o = s->voices + i;
    if (o->zone && z->group && o->zone->group == z->group && o->channel == channel && o->key != key) o->zone = NULL;
    if (!o->zone) {
      v = o;
      break;
    }
    // The one that is ending, or the oldest one, makes room.
    if ((o->part == 4) != (v->part == 4) ? o->part == 4 : (int32_t)(o->age - v->age) < 0) v = o;
  }
  double loud = (z->velocity >= 0 ? z->velocity : velocity) / 127.0;
  *v = (ApxVoice){.zone = z, .channel = channel, .key = key, .held = true, .at = (double)z->from, .gain = loud * loud * pow(10, -z->decibels / 20), .age = s->age++};
  if (z->cutoff > 0 && z->cutoff < s->rate * 0.45) {  // Butterworth of second order, by the "Audio EQ Cookbook"
    double w = 2 * M_PI * z->cutoff / s->rate, alpha = sin(w) * M_SQRT1_2, a0 = 1 + alpha;
    v->filters = true;
    v->b0 = v->b2 = (1 - cos(w)) / 2 / a0;
    v->b1 = (1 - cos(w)) / a0;
    v->a1 = -2 * cos(w) / a0;
    v->a2 = (1 - alpha) / a0;
  }
}
void ApxSynthNote(ApxSynth *s, int channel, int key, int velocity) {
  ApxChannel *c = s->channels + (channel & 15);
  channel &= 15;
  key &= 127;
  for (int i = 0; i < APX_VOICES; i++) {
    ApxVoice *v = s->voices + i;
    if (!v->zone || !v->held || v->channel != channel || v->key != key) continue;
    v->held = false;
    v->down = c->pedal && velocity <= 0;
    if (!v->down) letGo(v);
  }
  if (velocity <= 0 || !c->instrument) return;
  for (int i = 0; i < c->instrument->count; i++) {
    const ApxZone *z = c->instrument->zones + i;
    if (key >= z->lowKey && key <= z->highKey && velocity >= z->lowVelocity && velocity <= z->highVelocity) start(s, z, channel, key, velocity > 127 ? 127 : velocity);
  }
}
void ApxSynthControl(ApxSynth *s, int channel, int controller, int value) {
  channel &= 15;
  value &= 127;
  ApxChannel *c = s->channels + channel;
  switch (controller) {
    case 6: if (c->parameter == 0) c->range = value; break;
    case 7: c->volume = value / 127.0; break;
    case 10: c->pan = value == 64 ? 0 : fmax(-1, (value - 64) / 63.0); break;
    case 11: c->expression = value / 127.0; break;
    case 100: c->parameter = value == 0 && c->parameter != -2 ? 0 : -1; break;  // the range of the pitch wheel is 0 of 0
    case 101: c->parameter = value == 0 ? -1 : -2; break;
    case 64:
      c->pedal = value >= 64;
      for (int i = 0; i < APX_VOICES && !c->pedal; i++) {
        ApxVoice *v = s->voices + i;
        if (v->zone && v->channel == channel && v->down) v->down = false, letGo(v);
      }
      break;
    case 120:
      for (int i = 0; i < APX_VOICES; i++) if (s->voices[i].channel == channel) s->voices[i].zone = NULL;
      break;
    case 121: channelReset(c); break;
    case 123: case 124: case 125: case 126: case 127:
      for (int i = 0; i < APX_VOICES; i++) {
        ApxVoice *v = s->voices + i;
        if (v->zone && v->channel == channel) v->held = v->down = false, letGo(v);
      }
      break;
    default: break;
  }
}
void ApxSynthBend(ApxSynth *s, int channel, int value) { s->channels[channel & 15].bend = ((value & 0x3fff) - 8192) / 8192.0; }
void ApxSynthQuiet(ApxSynth *s) { for (int i = 0; i < APX_VOICES; i++) s->voices[i].zone = NULL; }
void ApxSynthForget(ApxSynth *s, const ApxInstrument *in) {
  for (int i = 0; i < 16; i++) if (s->channels[i].instrument == in) s->channels[i].instrument = NULL;
  for (int i = 0; i < APX_VOICES; i++) if (s->voices[i].zone >= in->zones && s->voices[i].zone < in->zones + in->count) s->voices[i].zone = NULL;
}
static float frameOf(const ApxZone *z, int64_t i) {
  if (i < z->from || i >= z->to || i >= z->count) return 0;
  if (z->floats) return z->floats[i * z->stride];
  return (int16_t)(z->shorts[2 * i] | z->shorts[2 * i + 1] << 8) / 32768.0f;
}
// The envelope so many seconds further on. Its attack is a line, what falls does so evenly in decibels: 100 of them in the time that is given.
static bool shape(ApxVoice *v, double seconds) {
  const ApxZone *z = v->zone;
  v->phase += seconds;
  if (v->part == 0) {
    if (v->phase < z->delay) return v->level = 0, true;
    v->phase -= z->delay, v->part = 1;
  }
  if (v->part == 1) {
    if (v->phase < z->attack) return v->level = v->phase / z->attack, true;
    v->phase -= z->attack, v->part = 2;
  }
  if (v->part == 2) {
    if (v->phase < z->hold) return v->level = 1, true;
    v->phase -= z->hold, v->part = 3;
  }
  if (v->part == 3) {
    double down = z->decay > 0 ? 100 * v->phase / z->decay : 144;
    v->level = pow(10, -fmin(down, z->sustain) / 20);
    return !(z->sustain >= 100 && down >= 100);
  }
  double down = 100 * v->phase / fmax(z->release, 0.005);  // never from one sample to the next: that is a click
  v->level = v->from * pow(10, -down / 20);
  return down < 100 && v->level > 1e-5;
}
void ApxSynthRun(ApxSynth *s, float *left, float *right, uint32_t frames) {
  enum { PIECE = 32 };  // frames for which loudness is a line
  for (int n = 0; n < APX_VOICES; n++) {
    ApxVoice *v = s->voices + n;
    if (!v->zone) continue;
    const ApxZone *z = v->zone;
    const ApxChannel *c = s->channels + v->channel;
    double step = stepOf(s, v), pan = fmax(-1, fmin(1, z->pan + c->pan)), gain = v->gain * c->volume * c->volume * c->expression * c->expression;
    double l = gain * cos((pan + 1) * M_PI / 4) * M_SQRT2, r = gain * sin((pan + 1) * M_PI / 4) * M_SQRT2;  // in the middle both are as they are
    bool alive = true;
    for (uint32_t done = 0; done < frames && alive;) {
      uint32_t some = frames - done < PIECE ? frames - done : PIECE;
      double before = v->level;
      alive = shape(v, some / s->rate);
      for (uint32_t i = 0; i < some; i++) {
        bool loops = z->loop == 1 || (z->loop == 2 && v->part != 4);
        if (loops && v->at >= (double)z->loopTo) v->at = (double)z->loopFrom + fmod(v->at - (double)z->loopFrom, (double)(z->loopTo - z->loopFrom));
        if (v->at >= (double)z->to) {
          alive = false;
          break;
        }
        int64_t k = (int64_t)v->at;
        float t = (float)(v->at - (double)k), y[4];
        for (int j = 0; j < 4; j++) {
          int64_t w = k + j - 1;
          if (loops && w >= z->loopTo) w = z->loopFrom + (w - z->loopTo) % (z->loopTo - z->loopFrom);
          else if (loops && w < z->loopFrom && v->at > (double)z->loopFrom + 1 ) w += z->loopTo - z->loopFrom;
          y[j] = frameOf(z, w);
        }
        // A curve of third order through the two in the middle.
        double x = y[1] + t * 0.5f * (y[2] - y[0] + t * (2 * y[0] - 5 * y[1] + 4 * y[2] - y[3] + t * (3 * (y[1] - y[2]) + y[3] - y[0])));
        v->at += step;
        if (v->filters) {
          double out = v->b0 * x + v->b1 * v->x1 + v->b2 * v->x2 - v->a1 * v->y1 - v->a2 * v->y2;
          v->x2 = v->x1, v->x1 = x, v->y2 = v->y1, v->y1 = out;
          x = out;
        }
        x *= before + (v->level - before) * (i + 1) / some;
        left[done + i] += (float)(x * l);
        right[done + i] += (float)(x * r);
      }
      done += some;
    }
    if (!alive) v->zone = NULL;
  }
}
