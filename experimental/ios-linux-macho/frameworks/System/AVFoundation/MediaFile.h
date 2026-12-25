// What a film or a sound in an MPEG-4 or QuickTime file says about itself: its tracks, lengths and texts. No sample is looked at.
// Plain C over a read callback, so that a file on a server needs only its headers, and so that tests/resources.py can run it alone.
#ifndef APX_MEDIAFILE_H
#define APX_MEDIAFILE_H
#include <stddef.h>
#include <stdint.h>

// Bytes from `at` on: as many as there are, at most n; -1 when they cannot be had.
typedef int64_t (*ApxMediaRead)(void *context, int64_t at, void *to, size_t n);
enum { ApxMediaFine, ApxMediaUnknown, ApxMediaDamaged, ApxMediaUnread, ApxMediaNoMemory };

typedef struct {
  uint32_t id, kind, codec;  // kind: 'vide', 'soun', 'text', ...; codec: the sample entry's, behind an encryption the one it had before
  int enabled, encrypted, reorders;
  uint32_t group;      // tracks of one number, unless it is 0, are alternatives to each other
  char language[4];    // ISO 639-2, "" when it is not known
  char *tag;           // BCP 47, or NULL
  double volume, width, height;  // width and height as they are shown, before the matrix
  int codedWidth, codedHeight;
  double matrix[6];    // a b c d tx ty
  uint32_t timescale;
  int64_t ticks;       // of the samples, in the track's timescale
  double start, seconds;  // in the film: what the edit list leaves empty before it, and how long it is with that
  uint64_t samples, bytes;
  uint32_t shortest;   // sample, in ticks
  uint32_t usualTicks, usualBytes;  // of a sample in a fragment that does not say it
  double rate;         // of sound: samples a second
  int channels, bits, isFloat, bigEndian;
  uint32_t object;     // of 'mp4a': the object type of its decoder, 0x40 for AAC
  uint32_t configKind; // 'avcC', 'hvcC', 'esds', 'alac', ... with its bytes, or 0
  const uint8_t *config;
  size_t configSize;
} ApxMediaTrack;

typedef struct {
  uint32_t key;      // '\251nam' and so on; 0: `name` says it
  char *name;        // "com.apple.quicktime.title", or "mean/name" of a ---- item
  uint32_t type;     // 1 UTF-8, 13 JPEG, 14 PNG, 0 binary, 21 signed and 22 unsigned number
  const uint8_t *bytes;
  size_t size;
} ApxMediaText;

typedef struct {
  uint32_t timescale;
  int64_t ticks;    // 0: the file does not say how long it is
  int fragmented;
  int64_t created;  // seconds since 1904, 0 when not known
  int count, texts;
  ApxMediaTrack *tracks;
  ApxMediaText *text;
  uint8_t *moov;    // the bytes that the others point into
} ApxMedia;

int ApxMediaOpen(ApxMediaRead read, void *context, int64_t size, ApxMedia **out);
// What a sound says in ID3 tags (`key`: 'TIT2', ...) or FLAC's comments (`name`: "TITLE"): only `text`, there are no tracks. MediaTags.c
int ApxMediaTags(const uint8_t *file, size_t size, ApxMedia **out);
void ApxMediaClose(ApxMedia *m);
#endif
