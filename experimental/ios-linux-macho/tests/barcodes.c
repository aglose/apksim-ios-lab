// Lays codes and sheets into pictures, turned, seen aslant, blurred, noisy, in uneven light, and has them read. Then rubbish. Run by
// barcodes.py, which says what the arguments are.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "QRCode.h"
#include "Scan.h"

typedef struct { const char *name; double scale, angle, slant, blur, noise, shade; int bars; } Way;  // bars: also for codes of bars
static const Way WAYS[] = {
    {"as it is", 1, 0, 0, 0, 0, 0, 1},       {"three times", 3, 0, 0, 0, 0, 0, 1},      {"4.4 times", 4.4, 0, 0, 0, 0, 0, 1},
    {"turned a little", 4, 17, 0, 0, 0, 0, 1}, {"turned by 45", 4, 45, 0, 0, 0, 0, 1},    {"on its side", 3, 90, 0, 0, 0, 0, 1},
    {"upside down", 3, 180, 0, 0, 0, 0, 1},  {"soft and noisy", 5, -100, 0, 1.2, 8, 0, 1}, {"slanted", 6, 0, 0.12, 0, 0, 0, 1},
    {"slanted and turned", 6, 30, 0.18, 1, 0, 0, 0}, {"in a shadow", 4, 0, 0, 0, 0, 0.6, 1}, {"grainy", 4, 0, 0, 0, 25, 0, 1},
};
static const struct { const char *name; int kind; } KINDS[] = {{"qr", APX_CODE_QR}, {"aztec", APX_CODE_AZTEC}, {"128", APX_CODE_128},
    {"39", APX_CODE_39}, {"93", APX_CODE_93}, {"ean13", APX_CODE_EAN13}, {"ean8", APX_CODE_EAN8}, {"upce", APX_CODE_UPCE},
    {"itf", APX_CODE_ITF}, {"codabar", APX_CODE_CODABAR}};
static int failed, passed;

static unsigned seed = 7;
static unsigned any(void) { return (seed = seed * 1103515245u + 12345u) >> 8 & 0xFFFFFF; }
static double part(void) { return any() / 16777216.0; }

// A sheet of w by h modules in the middle of a new picture; `corner` tells where its corners went.
static uint8_t *photo(const uint8_t *dark, int w, int h, int tall, const Way *t, int *side, ApxDot corner[4], int paper, int ink) {
  double half = hypot(w, h * tall) / 2 * t->scale * (1 + 2 * t->slant), quiet = tall > 1 ? 10 : 4;
  int d = *side = (int)(2 * half + 4 * quiet * t->scale) + 24;
  if ((d ^ (int)(w * t->scale)) & 1) d = ++*side;  // so that the modules are on whole pixels when nothing is turned
  double a = t->angle * M_PI / 180, c = cos(a), s = sin(a), k = t->slant / half;
  float *wide = malloc((size_t)(d * d) * sizeof *wide), *spare = malloc((size_t)(d * d) * sizeof *spare);
  uint8_t *out = malloc((size_t)(d * d));
  if (!wide || !spare || !out) abort();
  for (int y = 0; y < d; y++)
    for (int x = 0; x < d; x++) {
      double sum = 0;
      for (int i = 0; i < 9; i++) {
        double px = x + (i % 3 + 0.5) / 3 - d / 2.0, py = y + (i / 3 + 0.5) / 3 - d / 2.0, z = 1 - k * px - k * 0.5 * py;
        px /= z, py /= z;
        double u = (px * c + py * s) / t->scale + w / 2.0, v = ((py * c - px * s) / t->scale + h * tall / 2.0) / tall;
        double m = quiet, n = quiet / tall;
        int in = u >= 0 && v >= 0 && u < w && v < h, sheet = u >= -m && v >= -n && u < w + m && v < h + n;
        sum += dark && in && dark[(int)v * w + (int)u] ? ink : sheet ? paper : dark ? 215 : ink;
      }
      wide[y * d + x] = (float)(sum / 9 * (1 - t->shade * x / d));
    }
  int r = (int)ceil(t->blur * 3);
  for (int pass = 0; pass < 2 && r; pass++) {
    for (int y = 0; y < d; y++)
      for (int x = 0; x < d; x++) {
        double sum = 0, all = 0;
        for (int i = -r; i <= r; i++) {
          int p = pass ? y : x, q = p + i;
          if (q < 0 || q >= d) continue;
          double g = exp(-i * i / (2 * t->blur * t->blur));
          sum += g * wide[pass ? q * d + x : y * d + q], all += g;
        }
        spare[y * d + x] = (float)(sum / all);
      }
    float *swap = wide;
    wide = spare, spare = swap;
  }
  for (int i = 0; i < d * d; i++) {
    double v = wide[i] + t->noise * (part() + part() + part() + part() - 2) * 1.7;
    out[i] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v);
  }
  double m = dark ? 0 : quiet;
  for (int i = 0; i < 4; i++) {
    double u = ((i == 1 || i == 2 ? w + m : -m) - w / 2.0) * t->scale, v = ((i > 1 ? h * tall + m : -m) - h * tall / 2.0) * t->scale;
    double px = u * c - v * s, py = u * s + v * c, z = 1 + k * px + k * 0.5 * py;
    corner[i] = (ApxDot){px / z + d / 2.0, py / z + d / 2.0};
  }
  free(wide), free(spare);
  return out;
}

static double off(const ApxDot *a, const ApxDot *b) {
  double most = 0;
  for (int i = 0; i < 4; i++) most = fmax(most, hypot(a[i].x - b[i].x, a[i].y - b[i].y));
  return most;
}

static void codes(const char *path) {
  FILE *f = fopen(path, "r");
  static char line[1 << 20], name[16], message[1 << 16], rows[1 << 19];
  int w, h;
  if (!f) perror(path), exit(2);
  while (fgets(line, sizeof line, f)) {
    if (line[0] == '#' || sscanf(line, "%15s %65535s %d %d %524287s", name, message, &w, &h, rows) != 5) continue;
    size_t length = strlen(message) / 2;
    uint8_t *want = malloc(length), *dark = malloc((size_t)(w * h));
    if (!want || !dark) abort();
    for (size_t i = 0; i < length; i++) sscanf(message + 2 * i, "%2hhx", &want[i]);
    for (int i = 0; i < w * h; i++) {
      char digit[2] = {rows[i / 4], 0};
      dark[i] = strtol(digit, NULL, 16) >> (3 - i % 4) & 1;
    }
    int kind = 0;
    for (size_t i = 0; i < sizeof KINDS / sizeof *KINDS; i++) kind |= strcmp(name, KINDS[i].name) ? 0 : KINDS[i].kind;
    for (size_t i = 0; i < sizeof WAYS / sizeof *WAYS; i++) {
      if (h == 1 && !WAYS[i].bars) continue;
      if (h > 1 && w > 120 && (WAYS[i].slant || WAYS[i].blur)) continue;  // hundreds of small modules
      int side;
      ApxDot corner[4];
      uint8_t *g = photo(dark, w, h, h == 1 ? 40 : 1, &WAYS[i], &side, corner, 250, 12);
      ApxCode *found = apx_codes_find(g, side, side, APX_CODE_ALL);
      const char *bad = !found ? "not found" : found->next ? "more than one" : found->kind != kind ? "another kind"
          : found->length != length || memcmp(found->message, want, length) ? "another message" : NULL;
      double d = found && h > 1 ? off(found->corner, corner) : 0;
      if (!bad && d > 1.2 * WAYS[i].scale) bad = "corners elsewhere";
      if (bad) failed++, printf("FAIL %s of %zu bytes, %s: %s (%.1f)\n", name, length, WAYS[i].name, bad, d);
      else passed++;
      apx_codes_free(found);
      // Only what is asked for.
      found = apx_codes_find(g, side, side, APX_CODE_ALL & ~kind);
      if (found) failed++, printf("FAIL %s %s: kind %d although it was not asked for that\n", name, WAYS[i].name, found->kind);
      apx_codes_free(found);
      free(g);
    }
    free(want), free(dark);
  }
  fclose(f);
}

static void sheets(void) {
  const ApxQuadRules rules = {0.3, 1, 0.1, 30, 0};
  for (size_t i = 0; i < sizeof WAYS / sizeof *WAYS; i++)
    for (int turn = 0; turn < 2; turn++) {
      Way way = WAYS[i];
      way.scale *= 3;
      if (way.shade) way.shade = 0.2;
      int side;
      ApxDot corner[4];
      uint8_t *g = photo(NULL, 40, 62, 1, &way, &side, corner, turn ? 60 : 200, turn ? 170 : 90);
      ApxQuad q[4];
      int n = apx_quads_find(g, side, side, &rules, q, 4);
      double best = 1e9;  // the corners may begin elsewhere when it is turned
      for (int k = 0; n && k < 4; k++) {
        ApxDot p[4];
        for (int j = 0; j < 4; j++) p[j] = q[0].corner[(j + k) % 4];
        best = fmin(best, off(p, corner));
      }
      if (n != 1 || best > 2) failed++, printf("FAIL sheet, %s: %d found, %.1f pixels off\n", way.name, n, best);
      else passed++;
      free(g);
    }
}

static void nothing(void) {  // pictures without anything
  const ApxQuadRules rules = {0, 1, 0.1, 45, 0};
  for (int i = 0; i < 24; i++) {
    int w = 200 + (int)(any() % 200), h = 200 + (int)(any() % 200);
    uint8_t *g = malloc((size_t)(w * h));
    if (!g) abort();
    double cx = w * part(), cy = h * part(), step = 3 + part() * 20;
    for (int y = 0; y < h; y++)
      for (int x = 0; x < w; x++) {
        double r = hypot(x - cx, y - cy);
        g[y * w + x] = (uint8_t)(i % 4 == 0 ? any() & 255 : i % 4 == 1 ? 127 + 120 * sin(r / step) : i % 4 == 2 ? 127 + 120 * sin(x / step) : r < 70 ? 20 : 220);
      }
    ApxCode *c = apx_codes_find(g, w, h, APX_CODE_ALL);
    if (c) failed++, printf("FAIL a code of kind %d in picture %d without any\n", c->kind, i);
    apx_codes_free(c);
    ApxQuad q[4];
    if (i % 4 && apx_quads_find(g, w, h, &rules, q, 4)) failed++, printf("FAIL a rectangle in picture %d without any\n", i);
    free(g);
  }
}

static void rubbish(int rounds) {
  static uint8_t d[APX_QR_MOST * APX_QR_MOST];
  for (int i = 0; i < rounds; i++) {
    int side = 17 + 4 * (1 + (int)(any() % (i % 50 ? 6 : 40)));
    if (i % 2) {
      uint8_t m[40];
      for (int k = 0; k < 40; k++) m[k] = (uint8_t)any();
      side = apx_qr_code(m, any() % 40, (int)(any() % 4), -1, d);
      for (int n = (int)(any() % 20); n; n--) d[any() % (unsigned)(side * side)] ^= 1;
    } else
      for (int k = 0; k < side * side; k++) d[k] = any() & 1;
    ApxCode *c = calloc(1, sizeof *c);
    if (!c) abort();
    if (apx_qr_read(d, side, c)) {
      if (!(i % 2)) failed++, printf("FAIL a message in random modules\n");
      // What was read makes the same code again.
      static uint8_t again[APX_QR_MOST * APX_QR_MOST];
      if (apx_qr_words(c->words, c->word_count, c->version, c->level, c->mask, again) != side) failed++, printf("FAIL its codewords make no code\n");
      int other = 0;
      for (int k = 0; k < side * side; k++) other += d[k] != again[k];
      if (other > 20) failed++, printf("FAIL %d modules differ in the code that its codewords make\n", other);
    }
    apx_codes_free(c);
  }
  for (int i = 0; i < rounds / 100; i++) {
    int w = 1 + (int)(any() % 90), h = 1 + (int)(any() % 90);
    uint8_t *g = malloc((size_t)(w * h));
    if (!g) abort();
    for (int k = 0; k < w * h; k++) g[k] = (uint8_t)(i % 2 ? any() % 2 * 255 : any());
    apx_codes_free(apx_codes_find(g, w, h, APX_CODE_ALL));
    ApxQuad q[2];
    apx_quads_find(g, w, h, &(ApxQuadRules){0, 1, 0, 90, 0}, q, 2);
    free(g);
  }
}

int main(int count, char **argument) {
  if (count < 3) return 2;
  if (atoi(argument[2])) rubbish(atoi(argument[2]));
  else codes(argument[1]), sheets(), nothing();
  printf("%d read, %d failed\n", passed, failed);
  return failed > 0;
}
