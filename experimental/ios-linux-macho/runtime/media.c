// The decoders of films and sounds: the plugin with the capability media-decoder (PLUGINS.md), opened when a film first needs one.
#include "host.h"
#include "media_decoder.h"
#include "plugin.h"

#include <dlfcn.h>

_Static_assert((int)APX_MEDIA_DECODER_VERSION == (int)APX_API_MEDIA_DECODER, "one number for plugin.h and media_decoder.h");
static const ApxMediaDecoder *table;
static void open_it(void) {
  void *lib = apx_plugin_open(APX_CAP_MEDIA_DECODER, APX_API_MEDIA_DECODER);
  if (!lib) return;
  ApxMediaDecoderEntry entry = (ApxMediaDecoderEntry)dlsym(lib, APX_MEDIA_DECODER_ENTRY);
  const ApxMediaDecoder *t = entry ? entry(APX_MEDIA_DECODER_VERSION) : NULL;
  if (!t || t->version != APX_MEDIA_DECODER_VERSION) {
    apx_gap("decoders for video and sound (the plugin has not the functions of media_decoder.h)");
    return;
  }
  fprintf(stderr, "[apksim] decoders: %s\n", t->about);
  table = t;
}
const ApxMediaDecoder *apx_media_decoder(void) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, open_it);
  return table;
}
