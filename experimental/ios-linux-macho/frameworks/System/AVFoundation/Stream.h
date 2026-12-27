// HTTP Live Streaming (RFC 8216): a playlist with its segments, their pictures and their sound. A phone goes from one variant to another as the network
// allows; here the first one that can be read is played to its end.
#ifndef APX_STREAM_H
#define APX_STREAM_H
#import "Film.h"
#include "Playlist.h"

@interface ApxStreamSegment : NSObject {
 @package
  int64_t _number, _turn;  // _turn: times go on only among those of one number
  double _start, _seconds;  // in the film
  NSURL *_url, *_map, *_key, *_mapKey;  // _map: what comes before it, or nil; the keys are nil for what is not locked
  int64_t _at, _length, _mapAt, _mapLength;
  NSData *_iv, *_mapIV;
  BOOL _missing;
}
@end

static const int64_t ApxStreamMostText = 64 << 20;  // bytes: what is longer is no playlist
@interface ApxStream : NSObject {
 @package
  NSURL *_url;      // of the playlist with the segments
  double _target;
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
- (double)begin;                         // where to play from when nobody says it
- (double)live;                          // the place nearest to the end from which what still grows can be played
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
  double _first, _last;    // the earliest of them, and the end of the latest
  double _moved, _end;     // from that clock to the film's, and where its last picture ends there; ApxStreamFilm's
  double _wraps;           // after so many seconds its clock begins anew; 0: never
  NSData *_bytes;
  BOOL _startCodes;        // and the decoder's config is in the stream
  ApxSamples *_sound;      // the packets of the first sound, or NULL; they lie in _soundBytes
  NSData *_soundBytes;
  AVAssetTrack *_soundTrack;  // of _tracks
  double _soundFirst;      // when the first packet is heard, by the stream's clock; NAN: it does not say it
}
@end
@interface ApxStreamLoader : NSObject
- (instancetype)initWithStream:(ApxStream *)stream asset:(AVAsset *)asset;
- (ApxStreamPart *)part:(ApxStreamSegment *)segment error:(NSError **)error;  // waits for it
- (void)ahead:(ApxStreamSegment *)segment;  // it will be wanted soon
- (void)cancel;
@end
// The sound of a stream from a time of the film on, as --audio on sends it out: stereo S16 at 48 kHz. It loads segments of its own.
@interface ApxStreamSound : NSObject
- (instancetype)initWithStream:(ApxStream *)stream asset:(AVAsset *)asset from:(double)from until:(double)until speed:(double)speed;
- (UInt32)give:(int16_t *)out most:(UInt32)most failed:(BOOL *)failed;  // waits for segments; 0: the end. One thread at a time
- (void)cancel;                                                          // any thread
@end
@interface ApxStreamFilm : NSObject <ApxPictures>
- (instancetype)initWithStream:(ApxStream *)stream asset:(AVAsset *)asset track:(AVAssetTrack *)track;  // as ApxFilm's
@end
#endif
