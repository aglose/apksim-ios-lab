// What GIF and PNG have in common: the list of the frames, and one picture composed over the other.
#include <stdlib.h>
#include <string.h>
#include "Gif.h"

static bool covers(const ApxMovie *m, const ApxFrame *f) {
  return !f->x && !f->y && f->w >= m->width && f->h >= m->height;
}

bool ApxMovieAdd(ApxMovie *m, const ApxFrame *frame) {
  if (m->count == m->room) {
    int room = m->room ? m->room * 2 : 16;
    ApxFrame *bigger = realloc(m->frames, (size_t)room * sizeof *bigger);
    if (!bigger) return false;
    m->frames = bigger, m->room = room;
  }
  ApxFrame *f = &m->frames[m->count];
  *f = *frame;
  f->fresh = m->empty;
  f->opaque = (frame->opaque && covers(m, f)) || (m->full && (frame->opaque || f->blend));
  if (f->after == APX_KEEP) m->full = f->opaque, m->empty = false;
  if (f->after == APX_CLEAR) m->full = false, m->empty = f->fresh || covers(m, f);
  m->count++;
  return true;
}

ApxMovie *ApxMovieRead(const uint8_t *data, size_t length) {
  bool gif = length >= 13 && !memcmp(data, "GIF8", 4), png = length >= 33 && !memcmp(data, "\x89PNG\r\n\x1a\n", 8);
  ApxMovie *m = gif || png ? calloc(1, sizeof *m) : NULL;
  if (!m) return NULL;
  m->data = data, m->length = length, m->png = png, m->loops = m->at = -1, m->empty = true;
  if (png) ApxPngScan(m);
  else ApxGifScan(m);
  if (m->count && m->width > 0 && m->height > 0) return m;
  ApxMovieFree(m);
  return NULL;
}

void ApxMovieFree(ApxMovie *m) {
  if (!m) return;
  free(m->frames), free(m->canvas), free(m);
}

void ApxMovieGoOn(ApxMovie *m, ApxMovie *before) {
  if (m->canvas || m->width != before->width || m->height != before->height || before->at >= m->count) return;
  m->canvas = before->canvas, m->at = before->at;
  before->canvas = NULL, before->at = -1;
}

static int draw(const ApxMovie *m, int i, uint32_t *canvas) {
  return m->png ? ApxPngFrameDraw(m, &m->frames[i], canvas) : ApxGifFrameDraw(m, &m->frames[i], canvas);
}
static void leave(const ApxMovie *m, const ApxFrame *f) {
  int w = m->width - f->x < f->w ? m->width - f->x : f->w;
  for (int y = f->y; w > 0 && y < f->y + f->h && y < m->height; y++)
    memset(m->canvas + (size_t)y * m->width + f->x, 0, (size_t)w * 4);
}

bool ApxMovieDraw(ApxMovie *m, int i, uint32_t *pixels) {
  size_t area = (size_t)m->width * m->height;
  if (i < 0 || i >= m->count || m->width > APX_PICTURE_SIDE || m->height > APX_PICTURE_SIDE || area > APX_PICTURE_AREA)
    return false;
  const ApxFrame *f = &m->frames[i];
  if (m->count == 1) {  // no other needs a canvas
    memset(pixels, 0, area * 4);
    return draw(m, i, pixels) > 0;
  }
  int from = i;
  while (!m->frames[from].fresh && from != m->at + 1) from--;
  if (!m->canvas && !(m->canvas = malloc(area * 4))) return false;
  if (m->frames[from].fresh) memset(m->canvas, 0, area * 4);
  for (; from < i; from++) {
    const ApxFrame *old = &m->frames[from];
    if (old->after == APX_KEEP && draw(m, from, m->canvas) < 0) return m->at = -1, false;
    if (old->after == APX_CLEAR) leave(m, old);
  }
  m->at = i - 1;
  // A frame that goes away again, and one that is not all there yet, is drawn beside the canvas, which stays as it is.
  bool beside = f->after == APX_RESTORE || !f->whole;
  int any;
  if (beside) {
    memcpy(pixels, m->canvas, area * 4);
    any = draw(m, i, pixels);
  } else {
    any = draw(m, i, m->canvas);
    if (any < 0) return m->at = -1, false;  // the next one starts from a clear canvas
    memcpy(pixels, m->canvas, area * 4);
    if (f->after == APX_CLEAR) leave(m, f);
    m->at = i;
  }
  return any > 0 || (!any && i);
}
