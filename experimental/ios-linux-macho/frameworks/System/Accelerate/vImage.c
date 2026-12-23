#include <Accelerate/Accelerate.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define ROW(b, y) ((uint8_t *)(b)->data + (size_t)(y) * (b)->rowBytes)
static vImage_Error check(const vImage_Buffer *src, const vImage_Buffer *dest) {
  if (!src || !dest || !src->data || !dest->data) return kvImageNullPointerArgument;
  return dest->width > src->width || dest->height > src->height ? kvImageRoiLargerThanInputBuffer : kvImageNoError;
}
static inline long clamp(long v, long last) { return v < 0 ? 0 : v > last ? last : v; }

// The mean of a box around each pixel: sums of the columns that move down with the rows, and a sum along them.
vImage_Error vImageBoxConvolve_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, void *temp,
                                        vImagePixelCount x0, vImagePixelCount y0, uint32_t kh, uint32_t kw,
                                        const Pixel_8888 background, vImage_Flags flags) {
  if (flags & kvImageGetTempBufferSize) return 0;  // it takes what it needs itself
  vImage_Error e = check(src, dest);
  if (e) return e;
  if (!(kh & 1) || !(kw & 1)) return kvImageInvalidKernelSize;
  int fill = (flags & kvImageBackgroundColorFill) != 0;
  if (!fill && !(flags & (kvImageEdgeExtend | kvImageTruncateKernel | kvImageCopyInPlace)))
    return kvImageInvalidEdgeStyle;
  if (x0 + dest->width > src->width || y0 + dest->height > src->height) return kvImageRoiLargerThanInputBuffer;
  if (fill && !background) return kvImageNullPointerArgument;
  int cut = !fill && (flags & kvImageTruncateKernel), copy = !fill && (flags & kvImageCopyInPlace);
  static const uint8_t none[4];
  if (cut) {  // what is outside adds nothing, and is not counted below
    fill = 1;
    background = none;
  }
  long w = (long)src->width, h = (long)src->height, rx = kw / 2, ry = kh / 2;
  uint32_t(*column)[4] = calloc((size_t)w, sizeof *column);
  size_t bytes = (size_t)dest->width * 4;
  uint8_t *out = src->data == dest->data ? malloc(bytes * dest->height) : NULL;  // in place: written at the end
  if (!column || (src->data == dest->data && !out)) {
    free(column);
    free(out);
    return kvImageMemoryAllocationError;
  }
#define ADD(y, sign)                                                                        \
  do {                                                                                      \
    long at = (y);                                                                          \
    const uint8_t *p = fill && (at < 0 || at >= h) ? NULL : ROW(src, clamp(at, h - 1));     \
    for (long x = 0; x < w; x++)                                                            \
      for (int c = 0; c < 4; c++) column[x][c] += sign(uint32_t)(p ? p[4 * x + c] : background[c]); \
  } while (0)
  for (long y = (long)y0 - ry; y <= (long)y0 + ry; y++) ADD(y, +);
  uint32_t outside[4] = {0, 0, 0, 0};
  if (fill) for (int c = 0; c < 4; c++) outside[c] = background[c] * kh;
#define COLUMN(x) (fill && ((x) < 0 || (x) >= w) ? outside : column[clamp((x), w - 1)])
  uint64_t area = (uint64_t)kw * kh;
  for (long y = 0; y < (long)dest->height; y++) {
    if (y) {
      ADD((long)y0 + y + ry, +);
      ADD((long)y0 + y - ry - 1, -);
    }
    long row = (long)y0 + y, rows = clamp(row + ry, h - 1) - clamp(row - ry, h - 1) + 1;
    uint64_t sum[4] = {0, 0, 0, 0};
    for (long x = (long)x0 - rx; x <= (long)x0 + rx; x++)
      for (int c = 0; c < 4; c++) sum[c] += COLUMN(x)[c];
    uint8_t *q = out ? out + (size_t)y * bytes : ROW(dest, y);
    const uint8_t *same = ROW(src, (long)y0 + y) + 4 * x0;
    for (long x = (long)x0; x < (long)(x0 + dest->width); x++, q += 4, same += 4) {
      if (cut) area = (uint64_t)rows * (uint64_t)(clamp(x + rx, w - 1) - clamp(x - rx, w - 1) + 1);
      if (copy && (row < ry || row + ry >= h || x < rx || x + rx >= w)) memcpy(q, same, 4);
      else for (int c = 0; c < 4; c++) q[c] = (uint8_t)((sum[c] + area / 2) / area);
      if (flags & kvImageLeaveAlphaUnchanged) q[0] = same[0];
      const uint32_t *in = COLUMN(x + rx + 1), *gone = COLUMN(x - rx);
      for (int c = 0; c < 4; c++) sum[c] += (uint64_t)in[c] - gone[c];
    }
  }
  if (out)
    for (size_t y = 0; y < dest->height; y++) memcpy(ROW(dest, y), out + y * bytes, bytes);
  free(out);
  free(column);
  return kvImageNoError;
}
// A pixel is a row vector: column c of the matrix makes channel c.
vImage_Error vImageMatrixMultiply_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest,
                                           const int16_t matrix[16], int32_t divisor, const int16_t *pre,
                                           const int32_t *post, vImage_Flags flags) {
  vImage_Error e = check(src, dest);
  if (e) return e;
  if (!matrix) return kvImageNullPointerArgument;
  if (!divisor) return kvImageInvalidParameter;
  for (size_t y = 0; y < dest->height; y++) {
    const uint8_t *p = ROW(src, y);
    uint8_t *q = ROW(dest, y);
    for (size_t x = 0; x < dest->width; x++, p += 4, q += 4) {
      int32_t in[4];
      uint8_t made[4];
      for (int c = 0; c < 4; c++) in[c] = p[c] + (pre ? pre[c] : 0);
      for (int c = 0; c < 4; c++) {
        int64_t v = post ? post[c] : 0;
        for (int r = 0; r < 4; r++) v += (int64_t)in[r] * matrix[4 * r + c];
        v /= divisor;
        made[c] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v);
      }
      if (flags & kvImageLeaveAlphaUnchanged) made[0] = p[0];
      memcpy(q, made, 4);
    }
  }
  return kvImageNoError;
}
// Each pixel of the result is the mean of what it covers when it shrinks, and between four pixels when it grows.
typedef struct {
  long first;
  int count;
  float *weights;
} Reach;
static Reach *reaches(size_t from, size_t to, float **weights) {
  double scale = (double)from / (double)to, radius = scale > 1 ? scale : 1;
  int most = (int)ceil(radius) * 2 + 1;
  Reach *all = malloc(to * sizeof *all);
  *weights = malloc(to * (size_t)most * sizeof **weights);
  if (!all || !*weights) {
    free(all);
    free(*weights);
    return NULL;
  }
  for (size_t i = 0; i < to; i++) {
    double middle = ((double)i + 0.5) * scale - 0.5, sum = 0;
    long first = (long)ceil(middle - radius), last = (long)floor(middle + radius);
    float *w = *weights + i * (size_t)most;
    int n = 0;
    for (long k = first; k <= last && n < most; k++, n++)
      sum += w[n] = (float)fmax(0, 1 - fabs((double)k - middle) / radius);
    for (int k = 0; k < n; k++) w[k] /= (float)sum;
    all[i] = (Reach){first, n, w};
  }
  return all;
}
typedef enum { U8 = 1, U16 = 2, F32 = 4 } Kind;  // and its size
static inline float get(const void *row, size_t i, Kind k) {
  return k == U8 ? ((const uint8_t *)row)[i] : k == U16 ? ((const uint16_t *)row)[i] : ((const float *)row)[i];
}
static vImage_Error scale(const vImage_Buffer *src, const vImage_Buffer *dest, vImage_Flags flags, size_t channels, Kind kind) {
  if (flags & kvImageGetTempBufferSize) return 0;
  if (!src || !dest || !src->data || !dest->data) return kvImageNullPointerArgument;
  size_t w = dest->width, h = dest->height, sh = src->height, n = w * channels;
  if (!w || !h || !src->width || !sh) return kvImageInvalidParameter;
  float *wx = NULL, *wy = NULL;
  Reach *across = reaches(src->width, w, &wx), *down = reaches(sh, h, &wy);
  float *rows = malloc(n * sh * sizeof *rows), *sum = malloc(n * sizeof *sum);
  if (across && down && rows && sum) {
    for (size_t y = 0; y < sh; y++) {
      float *q = rows + y * n;
      for (size_t x = 0; x < w; x++, q += channels) {
        float v[4] = {0, 0, 0, 0};
        for (int k = 0; k < across[x].count; k++) {
          size_t one = channels * (size_t)clamp(across[x].first + k, (long)src->width - 1);
          for (size_t c = 0; c < channels; c++) v[c] += across[x].weights[k] * get(ROW(src, y), one + c, kind);
        }
        memcpy(q, v, channels * sizeof *v);
      }
    }
    float top = kind == U8 ? 255 : 65535;
    for (size_t y = 0; y < h; y++) {
      memset(sum, 0, n * sizeof *sum);
      for (int k = 0; k < down[y].count; k++) {
        const float *row = rows + (size_t)clamp(down[y].first + k, (long)sh - 1) * n, by = down[y].weights[k];
        for (size_t x = 0; x < n; x++) sum[x] += by * row[x];
      }
      void *q = ROW(dest, y);
      if (kind == F32) memcpy(q, sum, n * sizeof *sum);
      else
        for (size_t x = 0; x < n; x++) {
          float v = sum[x] <= 0 ? 0 : sum[x] >= top ? top : sum[x] + 0.5f;
          if (kind == U8) ((uint8_t *)q)[x] = (uint8_t)v;
          else ((uint16_t *)q)[x] = (uint16_t)v;
        }
    }
  }
  vImage_Error e = across && down && rows && sum ? kvImageNoError : kvImageMemoryAllocationError;
  if (across) free(wx);
  if (down) free(wy);
  free(across);
  free(down);
  free(rows);
  free(sum);
  return e;
}
#define SCALE(name, channels, kind)                                                                               \
  vImage_Error name(const vImage_Buffer *src, const vImage_Buffer *dest, void *temp, vImage_Flags flags) { \
    return scale(src, dest, flags, channels, kind);                                                               \
  }
SCALE(vImageScale_ARGB8888, 4, U8)
SCALE(vImageScale_ARGB16U, 4, U16)
SCALE(vImageScale_ARGBFFFF, 4, F32)
SCALE(vImageScale_Planar8, 1, U8)
SCALE(vImageScale_Planar16U, 1, U16)
SCALE(vImageScale_PlanarF, 1, F32)

static vImage_Error three_of_four(const vImage_Buffer *src, const vImage_Buffer *dest, size_t from, size_t size) {
  vImage_Error e = check(src, dest);
  if (e) return e;
  for (size_t y = 0; y < dest->height; y++) {
    const uint8_t *p = ROW(src, y);
    uint8_t *q = ROW(dest, y);
    for (size_t x = 0; x < dest->width; x++) memmove(q + x * 3 * size, p + (x * 4 + from) * size, 3 * size);
  }
  return kvImageNoError;
}
vImage_Error vImageConvert_ARGB8888toRGB888(const vImage_Buffer *s, const vImage_Buffer *d, vImage_Flags f) { return three_of_four(s, d, 1, 1); }
vImage_Error vImageConvert_ARGB16UtoRGB16U(const vImage_Buffer *s, const vImage_Buffer *d, vImage_Flags f) { return three_of_four(s, d, 1, 2); }
vImage_Error vImageConvert_ARGBFFFFtoRGBFFF(const vImage_Buffer *s, const vImage_Buffer *d, vImage_Flags f) { return three_of_four(s, d, 1, 4); }
vImage_Error vImageConvert_RGBA8888toRGB888(const vImage_Buffer *s, const vImage_Buffer *d, vImage_Flags f) { return three_of_four(s, d, 0, 1); }

#define EACH_PIXEL(...)                                             \
  vImage_Error e = check(src, dest);                                \
  if (e) return e;                                                  \
  for (size_t y = 0; y < dest->height; y++) {                       \
    const uint8_t *p = ROW(src, y);                                 \
    uint8_t *q = ROW(dest, y);                                      \
    for (size_t x = 0; x < dest->width; x++, p += 4, q += 4) {      \
      uint8_t v[4] = {p[0], p[1], p[2], p[3]};                      \
      __VA_ARGS__                                                   \
    }                                                               \
  }                                                                 \
  return kvImageNoError;
vImage_Error vImagePermuteChannels_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, const uint8_t map[4],
                                            vImage_Flags f) {
  if (!map) return kvImageNullPointerArgument;
  for (int c = 0; c < 4; c++)
    if (map[c] > 3) return kvImageInvalidParameter;
  EACH_PIXEL(for (int c = 0; c < 4; c++) q[c] = v[map[c]];)
}
vImage_Error vImagePremultiplyData_RGBA8888(const vImage_Buffer *src, const vImage_Buffer *dest, vImage_Flags f) {
  EACH_PIXEL(for (int c = 0; c < 3; c++) q[c] = (uint8_t)((v[c] * v[3] + 127) / 255); q[3] = v[3];)
}
vImage_Error vImageUnpremultiplyData_RGBA8888(const vImage_Buffer *src, const vImage_Buffer *dest, vImage_Flags f) {
  EACH_PIXEL(for (int c = 0; c < 3; c++) {
    int whole = v[3] ? (v[c] * 255 + v[3] / 2) / v[3] : 0;
    q[c] = (uint8_t)(whole > 255 ? 255 : whole);
  } q[3] = v[3];)
}
