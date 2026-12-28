// HTTP Live Streaming's two formats that are not MPEG-4: playlists (RFC 8216) and MPEG transport streams (ISO/IEC 13818-1). Plain C over
// bytes, so that tests/resources.py can run it alone with damaged ones.
#ifndef APX_PLAYLIST_H
#define APX_PLAYLIST_H
#include <stddef.h>
#include <stdint.h>

// ---- Playlists: Playlist.c. The strings belong to the ApxPlaylist ----
typedef struct {
  const char *uri;
  int64_t at, length;  // of a part of what lies there; length 0: all of it
} ApxPlace;
enum { ApxKeyNone, ApxKeyWhole, ApxKeyOther };  // Whole: AES-128 over the whole segment
typedef struct {
  int method;
  const char *uri;
  uint8_t iv[16];
  int hasIV;  // else it is the number of the segment
} ApxPlaylistKey;
typedef struct {
  ApxPlace place;
  int key;                // that it is locked with, as a segment's
} ApxPlaylistMap;
typedef struct {
  ApxPlace place;
  double seconds, start;  // start: from the beginning of this playlist
  int64_t number;
  int64_t turn;           // the discontinuity sequence number: times go on only within one
  int map, key;           // of `maps` and `keys`; -1: none
  int missing;            // EXT-X-GAP
} ApxSegment;
typedef struct {
  const char *uri, *codecs, *audio, *subtitles, *captions;  // NULL: it does not say it
  double peak, average, rate;                    // bits a second (-1: unknown), pictures a second (0: unknown)
  int width, height;
} ApxVariant;
typedef struct {          // EXT-X-MEDIA: another sound or text for the same time
  uint32_t kind;          // 'soun', 'sbtl' or 'clcp'; 0: something else
  const char *uri, *group, *name, *language, *characteristics;  // uri NULL: it is in the variant itself
  int preferred, automatic, forced;
} ApxMediaChoice;
typedef struct { const char *name, *value; size_t length; } ApxPlaylistName;  // EXT-X-DEFINE; length: of the name, in the names of a playlist
typedef struct {
  int master;             // `variants` count, else `segments`
  int variantCount, segmentCount, mapCount, keyCount;
  ApxVariant *variants;
  ApxSegment *segments;
  ApxPlaylistMap *maps;
  ApxPlaylistKey *keys;
  int choiceCount, nameCount;
  ApxMediaChoice *choices;
  ApxPlaylistName *names;  // each a string of its own
  int ended, event, independent;
  double target, seconds;
  double begin;           // EXT-X-START, from the end when it is negative; NAN: not there
  char *text;
} ApxPlaylist;
int ApxPlaylistRead(const char *bytes, size_t size, ApxPlaylist **out);  // 0: fine; it is none, or has nothing in it
// The same with the names that it may import from the playlist before it, and with what stands behind the ? of its URL (or NULL).
int ApxPlaylistReadWith(const char *bytes, size_t size, const ApxPlaylistName *names, int count, const char *query, ApxPlaylist **out);
void ApxPlaylistFree(ApxPlaylist *p);

// ---- Transport streams: Transport.c ----
typedef struct {
  int64_t shown, decoded;  // 90000 a second, 33 bits: they begin anew after 26 hours
  size_t at, size;         // in ApxTransport.bytes
  int key;
} ApxTransportUnit;
typedef struct {
  int pid, type;      // the stream type of the program map
  uint32_t codec;     // as in a file: 'avc1', 'hvc1', 'mp4a', '.mp3', 'ac-3', 'ec-3'; 0: another one
  int encrypted;      // by SAMPLE-AES
  int64_t first;      // the earliest time; -1: none
  uint32_t packets;   // how many had a time
  int width, height;  // of pictures, without what is cut off; 0: not known
  int rate, channels; // of sound; 0: not known
} ApxTransportStream;
enum { ApxTransportStreams = 16 };
typedef struct {
  int count;
  ApxTransportStream stream[ApxTransportStreams];
  int picture;        // the stream whose pictures are in `units`; -1: there is none
  uint32_t unitCount;
  ApxTransportUnit *units;  // in the order of decoding
  uint8_t *bytes;     // with start codes (Annex B)
  size_t size;
  int sound;          // the first stream of AAC or MP3 that is not encrypted; -1: there is none
  uint8_t *heard;     // its frames, one behind the other (AAC with ADTS headers)
  size_t heardSize;
} ApxTransport;
int ApxIsTransport(const uint8_t *p, size_t n);
int ApxTransportRead(const uint8_t *p, size_t n, ApxTransport **out);  // 0: fine
void ApxTransportFree(ApxTransport *t);
#endif
