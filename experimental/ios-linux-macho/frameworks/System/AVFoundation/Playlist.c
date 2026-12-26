// Playlists of HTTP Live Streaming, after RFC 8216: what a player needs of them to find the segments. Tags that it does not know are left out,
// as the RFC wants it.
#include "Playlist.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

enum { MOST_LINES = 1 << 18 };  // segments, variants, maps and keys

typedef struct {
  void *p;
  int count, room;
} List;
static void *more(List *l, size_t size) {  // one more, all zero; NULL: there is no room
  if (l->count >= MOST_LINES) return NULL;
  if (l->count == l->room) {
    int room = l->room ? l->room * 2 : 16;
    void *p = realloc(l->p, (size_t)room * size);
    if (!p) return NULL;
    l->p = p;
    l->room = room;
  }
  return memset((char *)l->p + (size_t)l->count++ * size, 0, size);
}
static double number(const char *s) {  // decimal digits and a point, as the RFC has them: strtod would take more, and by the locale
  double v = 0, part = 1;
  int less = *s == '-';
  if (*s == '-' || *s == '+') s++;
  for (; *s >= '0' && *s <= '9'; s++) v = v * 10 + (*s - '0');
  if (*s == '.')
    for (s++; *s >= '0' && *s <= '9'; s++) v += (*s - '0') * (part /= 10);
  if (!(v < 1e12)) v = 1e12;
  return less ? -v : v;
}
static int64_t whole(const char *s) { return (int64_t)number(s); }

// The next attribute of a list, NAME=value or NAME="value": both end up as strings of their own in the text. 0: there is none.
static int attribute(char **at, char **name, char **value) {
  char *s = *at;
  while (*s == ' ' || *s == ',') s++;
  if (!*s) return 0;
  *name = s;
  while (*s && *s != '=' && *s != ',') s++;
  if (*s != '=') return 0;
  *s++ = 0;
  if (*s == '"') {
    *value = ++s;
    while (*s && *s != '"') s++;
    if (*s) *s++ = 0;
    while (*s && *s != ',') s++;
  } else {
    *value = s;
    while (*s && *s != ',') s++;
  }
  if (*s) *s++ = 0;
  *at = s;
  return 1;
}
static int range(const char *s, int64_t *at, int64_t *length) {  // "n[@o]"; 1: with o
  *length = whole(s);
  if (*length < 0) *length = 0;
  const char *o = strchr(s, '@');
  if (o) *at = whole(o + 1) < 0 ? 0 : whole(o + 1);
  return o != NULL;
}
static int hex(char c) { return c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : -1; }
static void readIV(const char *s, ApxPlaylistKey *k) {
  if (s[0] != '0' || (s[1] != 'x' && s[1] != 'X')) return;
  s += 2;
  size_t n = strspn(s, "0123456789abcdefABCDEF");
  if (!n || n > 32) return;
  for (size_t i = 0; i < n; i++) k->iv[15 - i / 2] |= (uint8_t)(hex(s[n - 1 - i]) << (i % 2 * 4));
  k->hasIV = 1;
}
static char *after(char *line, const char *tag) {
  size_t n = strlen(tag);
  return strncmp(line, tag, n) ? NULL : line + n;
}

void ApxPlaylistFree(ApxPlaylist *p) {
  if (!p) return;
  free(p->variants);
  free(p->segments);
  free(p->maps);
  free(p->keys);
  free(p->text);
  free(p);
}
int ApxPlaylistRead(const char *bytes, size_t size, ApxPlaylist **out) {
  *out = NULL;
  if (size >= 3 && !memcmp(bytes, "\xef\xbb\xbf", 3)) bytes += 3, size -= 3;
  if (size < 7 || memcmp(bytes, "#EXTM3U", 7)) return -1;
  ApxPlaylist *p = calloc(1, sizeof *p);
  if (!p || !(p->text = malloc(size + 1))) goto fail;
  memcpy(p->text, bytes, size);
  p->text[size] = 0;
  p->begin = NAN;
  List variants = {0}, segments = {0}, maps = {0}, keys = {0};
  int64_t sequence = 0, turn = 0, partAt = 0, partLength = 0;
  int map = -1, key = -1, missing = 0, partSays = 0, wantsVariant = 0, inside = 0, full = 0;
  double seconds = 0, start = 0;
  char *end = p->text + size;
  for (char *line = p->text, *next; line < end && !full; line = next) {
    size_t n = strcspn(line, "\r\n");
    next = line + n + 1;
    line[n] = 0;  // the text has one more byte
    while (n && (line[n - 1] == ' ' || line[n - 1] == '\t')) line[--n] = 0;
    char *v, *name, *value;
    if (!n) continue;
    if (line[0] != '#') {
      if (wantsVariant) {
        ((ApxVariant *)variants.p)[variants.count - 1].uri = line;
        wantsVariant = 0;
      } else if (inside) {
        ApxSegment *last = segments.count ? (ApxSegment *)segments.p + segments.count - 1 : NULL;
        // A part that does not say where it begins goes on behind the one before, of the same file.
        if (partLength && !partSays) partAt = last && last->place.length && !strcmp(last->place.uri, line) ? last->place.at + last->place.length : 0;
        int64_t before = segments.count;
        ApxSegment *s = more(&segments, sizeof *s);
        if (!s) {
          full = 1;
          break;
        }
        *s = (ApxSegment){{line, partLength ? partAt : 0, partLength}, seconds, start, sequence + before, turn, map, key, missing};
        start += seconds;
        inside = missing = partSays = 0;
        partLength = seconds = 0;
      }
    } else if ((v = after(line, "#EXTINF:"))) {
      seconds = fmax(0, number(v));
      if (seconds > 86400) seconds = 86400;
      inside = 1;
    } else if ((v = after(line, "#EXT-X-BYTERANGE:"))) {
      partSays = range(v, &partAt, &partLength);
    } else if ((v = after(line, "#EXT-X-TARGETDURATION:"))) {
      p->target = fmin(86400, fmax(0, number(v)));
    } else if ((v = after(line, "#EXT-X-MEDIA-SEQUENCE:"))) {
      if (!segments.count) sequence = whole(v);
    } else if ((v = after(line, "#EXT-X-DISCONTINUITY-SEQUENCE:"))) {
      if (!segments.count) turn = whole(v);
    } else if (!strcmp(line, "#EXT-X-DISCONTINUITY")) {
      turn++;
    } else if (!strcmp(line, "#EXT-X-ENDLIST")) {
      p->ended = 1;
    } else if (!strcmp(line, "#EXT-X-GAP")) {
      missing = 1;
    } else if (!strcmp(line, "#EXT-X-INDEPENDENT-SEGMENTS")) {
      p->independent = 1;
    } else if ((v = after(line, "#EXT-X-PLAYLIST-TYPE:"))) {
      p->event = !strcmp(v, "EVENT");
    } else if (after(line, "#EXT-X-DEFINE:")) {
      p->variables = 1;
    } else if ((v = after(line, "#EXT-X-START:"))) {
      while (attribute(&v, &name, &value)) if (!strcmp(name, "TIME-OFFSET")) p->begin = number(value);
    } else if ((v = after(line, "#EXT-X-MAP:"))) {
      ApxPlaylistMap *m = more(&maps, sizeof *m);
      if (!m) {
        full = 1;
        break;
      }
      while (attribute(&v, &name, &value)) {
        if (!strcmp(name, "URI")) m->place.uri = value;
        if (!strcmp(name, "BYTERANGE")) range(value, &m->place.at, &m->place.length);
      }
      m->key = key;  // 4.3.2.4: a key is for the maps behind it, too
      map = m->place.uri ? maps.count - 1 : -1;
    } else if ((v = after(line, "#EXT-X-KEY:"))) {
      ApxPlaylistKey *k = more(&keys, sizeof *k);
      if (!k) {
        full = 1;
        break;
      }
      k->method = ApxKeyOther;
      const char *format = "identity";
      while (attribute(&v, &name, &value)) {
        if (!strcmp(name, "METHOD")) k->method = !strcmp(value, "NONE") ? ApxKeyNone : !strcmp(value, "AES-128") ? ApxKeyWhole : ApxKeyOther;
        if (!strcmp(name, "URI")) k->uri = value;
        if (!strcmp(name, "IV")) readIV(value, k);
        if (!strcmp(name, "KEYFORMAT")) format = value;
      }
      if (k->method == ApxKeyWhole && (!k->uri || strcmp(format, "identity"))) k->method = ApxKeyOther;
      key = k->method == ApxKeyNone ? -1 : keys.count - 1;
    } else if ((v = after(line, "#EXT-X-STREAM-INF:"))) {
      ApxVariant *a = wantsVariant ? (ApxVariant *)variants.p + variants.count - 1 : more(&variants, sizeof *a);
      if (!a) {
        full = 1;
        break;
      }
      *a = (ApxVariant){.peak = -1, .average = -1};
      while (attribute(&v, &name, &value)) {
        if (!strcmp(name, "BANDWIDTH")) a->peak = number(value);
        if (!strcmp(name, "AVERAGE-BANDWIDTH")) a->average = number(value);
        if (!strcmp(name, "FRAME-RATE")) a->rate = fmax(0, number(value));
        if (!strcmp(name, "CODECS")) a->codecs = value;
        if (!strcmp(name, "AUDIO")) a->audio = value;
        if (!strcmp(name, "SUBTITLES")) a->subtitles = value;
        if (!strcmp(name, "RESOLUTION")) {
          const char *x = strchr(value, 'x');
          a->width = (int)fmin(65536, fmax(0, number(value)));
          a->height = x ? (int)fmin(65536, fmax(0, number(x + 1))) : 0;
        }
      }
      wantsVariant = 1;
    } else if (after(line, "#EXT-X-MEDIA:")) {
      p->renditions++;
    }
  }
  if (wantsVariant) variants.count--;  // without a place
  p->variants = variants.p, p->variantCount = variants.count;
  p->segments = segments.p, p->segmentCount = segments.count;
  p->maps = maps.p, p->mapCount = maps.count;
  p->keys = keys.p, p->keyCount = keys.count;
  p->master = variants.count > 0;
  p->seconds = start;
  *out = p;
  return 0;
fail:
  ApxPlaylistFree(p);
  return -1;
}
