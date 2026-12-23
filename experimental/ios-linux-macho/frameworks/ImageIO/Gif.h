// Pictures of several frames, GIF and APNG: every frame composed over the ones before it.
#include <stdbool.h>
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
// The same for a PNG, animated or not. Of a file that is cut off, as much as there is, and clear pixels for the rest.
ApxGif *ApxPngDecode(const uint8_t *data, size_t length, int maxFrames);
bool ApxPngIsAnimated(const uint8_t *data, size_t length);
// malloc'ed files. GIF: at most 255 colours a frame, a pixel is there or it is not, delays in 1/100 s; loops -1 = none is written.
uint8_t *ApxGifEncode(const ApxGif *gif, size_t *length);
uint8_t *ApxPngEncode(const ApxGif *png, size_t *length);  // an animation, delays in ms
void ApxGifFree(ApxGif *gif);
