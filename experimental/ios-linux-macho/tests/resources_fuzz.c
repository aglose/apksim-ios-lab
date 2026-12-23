// Driver for tests/resources.py: runs the catalog and nib parsers of frameworks/UIKit/resources on a file.
//   car FILE                                     every asset for a few devices: one line each
//   pixels FILE NAME SCALE IDIOM DARK OUT        writes BGRA bytes and prints the asset
//   data FILE NAME OUT
//   nib FILE                                     objects, keys and values
//   fuzz SEED COUNT FILE...                      damages the files in memory and parses them
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../frameworks/UIKit/resources/ApxCar.h"
#include "../frameworks/UIKit/resources/ApxNib.h"

static uint8_t *slurp(const char *path, size_t *n) {
  FILE *f = fopen(path, "rb");
  if (!f) {
    perror(path);
    exit(2);
  }
  fseek(f, 0, SEEK_END);
  *n = (size_t)ftell(f);
  rewind(f);
  uint8_t *b = malloc(*n + 1);
  if (fread(b, 1, *n, f) != *n) exit(2);
  fclose(f);
  return b;
}

static uint32_t hash(const uint8_t *p, size_t n) {
  uint32_t h = 2166136261u;
  while (n--) h = (h ^ *p++) * 16777619u;
  return h;
}

static int quiet;

static void show(ApxCar *c, const char *name, const ApxCarTraits *t, ApxCarWant want) {
  ApxCarAsset a;
  if (!apx_car_find(c, name, want, t, &a)) return;
  char what[256] = "";
  uint32_t h = 0;
  if (a.kind == APX_CAR_BITMAP) {
    const char *why = NULL;
    uint8_t *p = apx_car_pixels(c, &a, &why);
    if (p) h = hash(p, 4 * (size_t)a.width * (size_t)a.height);
    snprintf(what, sizeof what, "%s", p ? "ok" : why);
    free(p);
  } else if (a.kind == APX_CAR_COLOR) {
    ApxCarColor k;
    if (apx_car_color(c, &a, &k)) {
      snprintf(what, sizeof what, "space %d: %.3f %.3f %.3f %.3f %s", k.space, k.components[0], k.components[1],
               k.components[2], k.components[3], k.system_name);
    }
  } else {
    size_t n;
    void *owned;
    const uint8_t *p = apx_car_data(c, &a, &n, &owned);
    if (p) h = hash(p, n);
    snprintf(what, sizeof what, p ? "%zu bytes" : "damaged", n);
    free(owned);
  }
  if (quiet) return;
  printf(
      "%s @%d idiom %d dark %d: kind %d %dx%d scale %d %s mode %d caps %g %g %g %g tile %d align %g %g %g %g %s | %08x "
      "%s\n",
      name, t->scale, t->idiom, t->dark, a.kind, a.width, a.height, a.scale, a.format, a.rendering_mode, a.cap_top,
      a.cap_left, a.cap_bottom, a.cap_right, a.resizable ? a.tile : -1, a.align_top, a.align_left, a.align_bottom,
      a.align_right, a.file, h, what);
}

static int car(const uint8_t *b, size_t n, int limit) {
  ApxCar *c = apx_car_open(b, n);
  if (!c) {
    if (!quiet) puts("not a catalog");
    return 1;
  }
  size_t count = apx_car_name_count(c);
  for (size_t i = 0; i < count && (int)i < limit; i++) {
    char name[256];
    if (apx_car_name(c, i, name, sizeof name) >= sizeof name) continue;
    for (int v = 0; v < (quiet ? 1 : 4); v++) {
      ApxCarTraits t = {.scale = v == 0 ? 3 : v == 1 ? 2 : v == 2 ? 1 : 3, .idiom = v == 1 ? 2 : 1, .dark = v == 3};
      for (int want = 0; want < 3; want++) show(c, name, &t, (ApxCarWant)want);
    }
  }
  apx_car_close(c);
  return 0;
}

static int nib(const uint8_t *b, size_t n) {
  ApxNib *x = apx_nib_open(b, n);
  if (!x) {
    if (!quiet) puts("not a nib");
    return 1;
  }
  for (uint32_t i = 0; i < apx_nib_object_count(x); i++) {
    uint32_t first, count;
    const char *name = apx_nib_object(x, i, &first, &count);
    if (!quiet) printf("#%u %s\n", i, name);
    for (uint32_t k = first; k < first + count; k++) {
      ApxNibValue v;
      if (!apx_nib_value(x, k, &v)) continue;
      uint32_t h = v.type == APX_NIB_DATA ? hash(v.data, v.size) : 0;
      const char *key = apx_nib_key(x, v.key);
      if (quiet) continue;
      printf("  %s %d ", key, v.type);
      if (v.type == APX_NIB_DATA) printf("%zu %08x\n", v.size, h);
      else if (v.type == APX_NIB_OBJECT) printf("#%u\n", v.object);
      else if (v.type == APX_NIB_FLOAT || v.type == APX_NIB_DOUBLE) printf("%g\n", v.real);
      else printf("%lld\n", (long long)v.integer);
    }
  }
  apx_nib_close(x);
  return 0;
}

static uint64_t state;
static uint32_t rnd(void) {
  state = state * 6364136223846793005ull + 1442695040888963407ull;
  return (uint32_t)(state >> 33);
}

int main(int argc, char **argv) {
  size_t n;
  if (argc >= 3 && !strcmp(argv[1], "car")) {
    uint8_t *b = slurp(argv[2], &n);
    int rc = car(b, n, 1 << 30);
    free(b);
    return rc;
  }
  if (argc >= 3 && !strcmp(argv[1], "nib")) {
    uint8_t *b = slurp(argv[2], &n);
    int rc = nib(b, n);
    free(b);
    return rc;
  }
  if (argc == 8 && !strcmp(argv[1], "pixels")) {
    uint8_t *b = slurp(argv[2], &n);
    ApxCar *c = apx_car_open(b, n);
    ApxCarTraits t = {.scale = atoi(argv[4]), .idiom = atoi(argv[5]), .dark = atoi(argv[6])};
    ApxCarAsset a;
    const char *why = "no such asset";
    if (!c || !apx_car_find(c, argv[3], APX_CAR_WANT_IMAGE, &t, &a)) return puts(why), 1;
    uint8_t *p = apx_car_pixels(c, &a, &why);
    if (!p) return printf("%s: %s\n", a.format, why), 1;
    show(c, argv[3], &t, APX_CAR_WANT_IMAGE);
    FILE *f = fopen(argv[7], "wb");
    fwrite(p, 4, (size_t)a.width * (size_t)a.height, f);
    fclose(f);
    free(p);
    apx_car_close(c);
    free(b);
    return 0;
  }
  if (argc == 5 && !strcmp(argv[1], "data")) {
    uint8_t *b = slurp(argv[2], &n);
    ApxCar *c = apx_car_open(b, n);
    ApxCarTraits t = {.scale = 2, .idiom = 1};
    ApxCarAsset a;
    size_t size;
    void *owned;
    if (!c || !apx_car_find(c, argv[3], APX_CAR_WANT_DATA, &t, &a)) return puts("no such asset"), 1;
    const uint8_t *p = apx_car_data(c, &a, &size, &owned);
    if (!p) return puts("damaged"), 1;
    printf("%s\n", a.uti);
    FILE *f = fopen(argv[4], "wb");
    fwrite(p, 1, size, f);
    fclose(f);
    free(owned);
    apx_car_close(c);
    free(b);
    return 0;
  }
  if (argc >= 5 && !strcmp(argv[1], "fuzz")) {
    quiet = 1;
    state = strtoull(argv[2], NULL, 10);
    int count = atoi(argv[3]), parsed = 0;
    for (int f = 4; f < argc; f++) {
      uint8_t *b = slurp(argv[f], &n);
      for (int i = 0; i < count; i++) {
        size_t size = rnd() % 8 ? n : rnd() % (n + 1);
        uint8_t *m = malloc(size ? size : 1);  // exactly as long, so that a read past the end is caught
        memcpy(m, b, size);
        for (uint32_t k = rnd() % 12 + 1; k && size; k--) {
          size_t at = rnd() % 3 ? rnd() % size : rnd() % (size < 4096 ? size : 4096);
          switch (rnd() % 4) {
            case 0: m[at] ^= (uint8_t)(1 << rnd() % 8); break;
            case 1: m[at] = (uint8_t)rnd(); break;
            case 2: m[at] = 0xff; break;
            default:
              for (size_t j = at; j < at + 4 && j < size; j++) m[j] = (uint8_t)(rnd() % 2 ? 0 : 0xff);
          }
        }
        parsed += !(n >= 10 && !memcmp(b, "NIBArchive", 10) ? nib(m, size) : car(m, size, 40));
        free(m);
      }
      free(b);
    }
    printf("%d of %d damaged files parsed\n", parsed, count * (argc - 4));
    return 0;
  }
  fputs("see the top of tests/resources_fuzz.c\n", stderr);
  return 2;
}
