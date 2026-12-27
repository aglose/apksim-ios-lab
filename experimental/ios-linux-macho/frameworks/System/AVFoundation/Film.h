// The pictures and sounds of a file for whoever shows or reads them: samples from its source, decoded by the plugin "video" (runtime/media_decoder.h).
#ifndef APX_FILM_H
#define APX_FILM_H
#import <CoreVideo/CoreVideo.h>
#import "AVPlayer_Private.h"
#import "MediaSource.h"
#include "media_decoder.h"

uint32_t ApxDecoderCodec(const ApxMediaTrack *t);  // the codec's name in media_decoder.h

// ---- The samples of a track. For one thread at a time, which waits for them; `cancel` is for any ----
@interface ApxTrackSamples : NSObject {
 @package
  ApxMediaSource *_source;
  AVAssetTrack *_track;
  const ApxMediaTrack *_t;  // the track's
  ApxSamples *_samples;     // once `open` said YES
  NSError *_error;
  BOOL _unread;  // because of that the source gave nothing, which may be otherwise the next time
  BOOL _empty;   // the track has no samples, and says so
  double _ends;  // no picture begins there or behind it: the edit list's end, or INFINITY
}
- (instancetype)initWithAsset:(AVAsset *)asset track:(AVAssetTrack *)track;  // the asset is loaded
- (BOOL)open;                               // NO: see _error
- (NSData *)bytesOf:(uint32_t)number;       // valid until the next call; nil: see _error
- (CMTime)timeOf:(uint32_t)number;          // when it is shown or heard, in the film
- (uint32_t)rankAt:(double)seconds;         // the place in _samples->shown of what is to be seen then
- (double)endOfRank:(uint32_t)rank;         // when the next one is to be seen; INFINITY: there is none
- (void)cancel;
@end

// ---- Pictures ----
@interface ApxFilmPicture : NSObject {
 @package
  CMTime _time, _length;
  uint32_t _rank;
}
- (instancetype)initWithPicture:(ApxPicture *)p info:(ApxPictureInfo)info track:(const ApxMediaTrack *)t;  // which it keeps no longer than the call
- (CGSize)size;  // in pixels, of the part that counts
- (void *)surfaceFor:(CGSize)size;  // a cairo image as least as large as that, if the picture is; the picture keeps it
- (CVPixelBufferRef)copyBuffer:(NSDictionary *)attributes;  // of Core Video; NULL for a format that it cannot be
- (CGImageRef)copyImageTurned:(AVAssetTrack *)track within:(CGSize)most;  // track nil: as it was recorded; most zero: as large as it is
@end
void ApxFilmPaint(void *cairo, void *surface, CGSize own, CGAffineTransform turn, double alpha);  // at 0 0, as large as `own`
CVPixelBufferRef ApxPictureCopyBuffer(const ApxMediaDecoder *d, ApxPicture *p, const ApxPictureInfo *info, const int clean[4], int matrix, int full, NSDictionary *attributes);

// What an ApxFilmScreen shows: a file's pictures (ApxFilm), or those of a stream (Stream.h). For one thread at a time but for `cancel`.
@protocol ApxPictures <NSObject>
- (ApxFilmPicture *)pictureAt:(double)seconds early:(void (^)(ApxFilmPicture *))early;
- (BOOL)opened;                  // it has pictures, whether or not that one could be decoded
- (void)from:(double *)from until:(double *)until of:(double)seconds;  // for which times the last picture is the answer, when it was asked for that one
- (double)lost:(double)seconds;  // where a picture is that needs none of those around that time
- (NSError *)error;
- (BOOL)unread;
- (void)cancel;
@end
@interface ApxFilm : NSObject <ApxPictures>
- (instancetype)initWithAsset:(AVAsset *)asset track:(AVAssetTrack *)track;  // nil: there is no decoder for it; the gap is told
// What is to be seen at a time. It waits, one thread at a time. early: when that takes long, what is on the way there, every now and then.
// nil: nothing can be decoded, see `error`.
- (ApxFilmPicture *)pictureAt:(double)seconds early:(void (^)(ApxFilmPicture *))early;
- (ApxFilmPicture *)pictureOfRank:(uint32_t)rank early:(void (^)(ApxFilmPicture *))early;
- (ApxFilmPicture *)keyPictureAt:(double)seconds notBefore:(double)first;  // a key picture, which is quick; nil: there is none so near
- (double)lost:(double)seconds;  // where a picture is that needs none of those around that time
- (ApxTrackSamples *)samples;  // opened; nil: see `error`
- (NSError *)error;
- (BOOL)empty;   // why `samples` gave nothing: there are none
- (BOOL)unread;  // why there was no picture: the source gave nothing. It may the next time
- (void)cancel;
@end

// ---- What an item shows: one for all its layers and outputs ----
@interface ApxFilmScreen : NSObject
- (instancetype)initWithFilm:(id<ApxPictures>)film changed:(dispatch_block_t)changed;  // which runs on a thread of its own
// The newest picture that is ready, and on its way is the one of `place`. For that one it waits no longer than `patience`. nil: none yet.
- (ApxFilmPicture *)pictureAt:(double)place patience:(double)seconds;
- (BOOL)failed;             // there is none for now that could be decoded, and none is on its way
- (void)drawn:(ApxFilmPicture *)p room:(CGSize)size;  // so large it was needed; the next ones are made so before they are asked for
// For the clock of a playing film, frame by frame: brings the next picture on its way, and says whether to draw. render: how many times the screen
// was drawn so far. A picture that a drawing left out is not seen by anybody, and drawn no more until something else brings it back.
- (BOOL)turns:(double)place render:(unsigned)render;
- (BOOL)late:(double)place;   // what was drawn last is not what is to be seen now
- (BOOL)works;                // a picture is on its way, and it is the first try: one that failed may take for ever
- (void)jumped;               // the item has gone to another place
- (BOOL)stale:(double)place;  // what it shows is from before that
- (BOOL)retries;             // its source gave nothing, and is asked again soon
- (BOOL)rests:(double)place;  // it has failed for good
- (void)stop;
@end
#endif
