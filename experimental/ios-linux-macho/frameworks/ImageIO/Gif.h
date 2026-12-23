// A GIF decoder: every frame composed over the ones before it.
#include <stddef.h>
#include <stdint.h>
#include "CoreGraphics/CGCairo.h"
typedef struct {
  double delay;  // seconds, as in the file
  uint32_t *pixels;  // premultiplied ARGB, width x height
} ApxGifFrame;
typedef struct {
  int width, height, count, loops;  // loops: 0 = for ever, -1 = no loop count in the file
  ApxGifFrame *frames;
} ApxGif;
// At most maxFrames frames. NULL for what is not a GIF or has no whole frame.
ApxGif *ApxGifDecode(const uint8_t *data, size_t length, int maxFrames);
void ApxGifFree(ApxGif *gif);
