// HTTP Live Streaming (RFC 8216): a playlist with its segments, and their pictures. A phone goes from one variant to another as the network
// allows; here the first one that can be read is played to its end.
#ifndef APX_STREAM_H
#define APX_STREAM_H
#import "Film.h"
#include "Playlist.h"

@interface ApxStreamSegment : NSObject {
 @package
  int64_t _number, _turn;  // _turn: times go on only among those of one number
  double _start, _seconds;  // in the film
  NSURL *_url, *_map, *_key;  // _map: what comes before it, or nil
  int64_t _at, _length, _mapAt, _mapLength;
  NSData *_iv;
  BOOL _missing;
}
@end

@interface ApxStream : NSObject {
 @package
  NSURL *_url;      // of the playlist with the segments
  double _target;
  double _begin;    // where to play from when nobody says it, in the film
  double _peak, _average;  // bits a second, negative: unknown
  NSArray<AVAssetVariant *> *_variants;
  BOOL _locked;     // by keys that only an app or FairPlay has
}
- (instancetype)initWithURL:(NSURL *)url source:(ApxMediaSource *(^)(NSURL *))source;  // of the first playlist; source: where the bytes of a place come from
- (NSError *)open:(NSData *)playlist;    // nil: fine
- (BOOL)refresh;                         // looks whether there are more segments; NO: it could not be read
- (BOOL)ended;                           // no more will come
- (double)from;                          // the times that there are segments for
- (double)until;
- (ApxStreamSegment *)segmentAt:(double)seconds;  // the nearest one; nil: there are none
- (ApxStreamSegment *)behind:(int64_t)number;     // the next one that is not left out; nil: there is none so far
- (ApxStreamSegment *)before:(int64_t)number;
- (int)requests:(int64_t *)bytes;
- (void)cancel;                          // what `open` and `refresh` wait for
@end

// A segment with its pictures.
@interface ApxStreamPart : NSObject {
 @package
  ApxStreamSegment *_segment;
  NSArray<AVAssetTrack *> *_tracks;
  AVAssetTrack *_picture;  // of _tracks, or nil
  struct ApxStreamUnit { double shown, length; size_t at, size; int key; } *_units;  // `shown` by the stream's own clock, in seconds
  uint32_t _count;
  double _first;           // the earliest of them
  double _wraps;           // after so many seconds its clock begins anew; 0: never
  NSData *_bytes;
  BOOL _startCodes;        // and the decoder's config is in the stream
}
@end
@interface ApxStreamLoader : NSObject
- (instancetype)initWithStream:(ApxStream *)stream asset:(AVAsset *)asset;
- (ApxStreamPart *)part:(ApxStreamSegment *)segment error:(NSError **)error;  // waits for it
- (void)ahead:(ApxStreamSegment *)segment;  // it will be wanted soon
- (void)cancel;
@end
@interface ApxStreamFilm : NSObject <ApxPictures>
- (instancetype)initWithStream:(ApxStream *)stream asset:(AVAsset *)asset track:(AVAssetTrack *)track;  // as ApxFilm's
@end
#endif
