// Between the files of AVFoundation's player: assets, items, players and layers.
#ifndef APX_AVPLAYER_PRIVATE_H
#define APX_AVPLAYER_PRIVATE_H
#import <AVFoundation/AVFoundation.h>
#import "ApxSystem_Private.h"
#include "MediaFile.h"
@class ApxMediaSource, ApxFilmScreen, ApxStream, ApxRendition, ApxTexts, ApxCue;

NSError *ApxMediaError(NSInteger code, NSString *what, NSString *why);  // in AVFoundationErrorDomain
NSError *ApxMediaRaised(NSException *e);  // for the threads of its own, where nobody else would catch it: a bad film ends no app
NSString *ApxMediaCode(uint32_t code);  // "avc1"
void ApxOnMainNow(void (^block)(void));  // at once on the main thread, else as ApxOnMain does

typedef void (*ApxAVObserveAccessFn)(id object, const char *key);
typedef void (*ApxAVObserveChangeFn)(id object, const char *key, BOOL will);
void ApxAVSetObservationHooks(ApxAVObserveAccessFn access, ApxAVObserveChangeFn change);
void apx_av_note_playback_object(void);
void apx_av_access(id object, const char *key);
void apx_av_change(id object, const char *key, BOOL will);

#define SET_KEY(object, key, change)          \
  do {                                        \
    [object willChangeValueForKey:@key];      \
    change;                                   \
    [object didChangeValueForKey:@key];       \
  } while (0)

// ---- Assets ----
// An asset is read once, as a whole, on a thread of its own: its state is that of all its keys. UNDOCUMENTED: iOS loads them one by one.
@interface AVAsset () {
 @package
  NSCondition *_change;  // guards what follows until _state is one of the last three; from then on nothing changes
  AVKeyValueStatus _state;
  NSError *_error;    // why it could not be read
  NSError *_problem;  // why it cannot be played, though it was read
  CMTime _duration;
  NSArray<AVAssetTrack *> *_tracks;
  NSArray<AVMetadataItem *> *_metadata;
  NSMutableArray<dispatch_block_t> *_waiting;
}
- (BOOL)_apxServes;  // its bytes come from a server or from the app
- (int)_apxRequests:(int64_t *)bytes status:(int *)status;
- (BOOL)_apxNeedsMain;  // while it loads, the main queue has to run
- (void)_apxLoad:(dispatch_block_t)done;  // `done` runs on another thread, or at once when it is loaded already
- (BOOL)_apxWait;                         // loads it if need be; NO when that failed
- (void)_apxBegin;                        // starts the reading, which ends with _apxEnd; the reader does not keep the asset
- (void)_apxEnd:(AVKeyValueStatus)state error:(NSError *)error;
- (ApxMediaSource *)_apxSource;  // one more, for whoever reads samples; nil when there is nothing to read them from
- (ApxStream *)_apxStream;     // of HTTP Live Streaming, or nil
- (void)_apxWithin:(double)peak size:(CGSize)size;  // limits for the variant of a stream that is not read so far; 0: none
- (AVAssetTrack *)_apxPicture;  // the first track with pictures
- (NSString *)_apxPictureName;  // "H.264 1280x720" of the first track with pictures, nil when there is none
- (CGSize)_apxPictureSize;      // as it is shown
@end
@interface AVAssetTrack ()
- (instancetype)_initApxWithAsset:(AVAsset *)asset track:(const ApxMediaTrack *)t scale:(int32_t)scale;
- (const ApxMediaTrack *)_apxMedia;  // without what it points to
- (NSData *)_apxConfig;
- (NSString *)_apxCodec;  // "H.264"
- (int)_apxGroup;  // tracks of one number are alternatives, 0: of none
@end
NSArray<AVMetadataItem *> *ApxMetadataOf(const ApxMedia *m, AVMetadataKeySpace keySpace);  // nil: that of iTunes or QuickTime
@interface AVMediaSelectionOption ()
- (AVAssetTrack *)_apxTrack;          // one of the two is there
- (ApxRendition *)_apxRendition;
@end
@interface AVMediaSelection ()
- (instancetype)_initApxWithAsset:(AVAsset *)asset;
@end
@interface AVMutableMediaSelection ()
- (void)_apxForgetGroup:(AVMediaSelectionGroup *)group;  // what was chosen there: it is chosen automatically again
@end

// ---- Items: each has a clock, which its player starts and stops ----
@interface AVPlayerItem () {
 @package
  __weak AVPlayer *_player;
  double _place, _started, _speed;  // where it was at _started on apx_now()'s clock, and how fast it goes on
  CMTime _exact;                    // the time that a seek asked for, while nothing has moved since
  id _seeking;                      // the end of the seek that is under way
  void (^_sought)(BOOL finished);   // whom to tell of it; there from the time that a seek is asked for, also before the item is ready
  BOOL _loading, _ended;            // _ended: it stands at its end, there is nothing to wait for
  ApxFilmScreen *_screen;           // its pictures, once somebody wants to see them
  NSMutableArray<AVPlayerItemOutput *> *_outputs;
  BOOL _told;                       // of the end that it stands at; only an end that was played to is told
  BOOL _stalled;                    // a stream that still grows has no more segments for now
}
- (ApxFilmScreen *)_apxScreen;         // nil when there is nothing to see, or no decoder for it; the gap is told
- (void)_apxCoverChanged;
- (BOOL)_apxCovered;                   // an app takes the pictures itself, and wants none in layers
- (void)_apxPrepare;                   // starts to load, once
- (double)_apxPlace;                   // seconds; any thread
- (double)_apxPlaceAt:(double)when;    // on apx_now()'s clock, if nothing changes until then
- (CMTime)_apxTimeAt:(double)when;
- (BOOL)_apxRuns;
- (void)_apxDropScreen;                // when nobody plays it any more
- (double)_apxStop;                    // where it stops in the direction that it goes in; INFINITY when it does not
- (BOOL)_apxReady;
- (double)_apxShore;                   // up to where there is something to play: a stream that still grows; else INFINITY
- (void)_apxStall;                     // it has come there, and waits
- (NSArray<ApxCue *> *)_apxTexts;      // the subtitles of now, or nil; the same object as long as they stay
- (BOOL)_apxTextsWork;                 // they are on their way
- (BOOL)_apxCatchUp;                   // before it runs: YES when its place was gone from its stream, and it stands somewhere else now
- (void)_apxPut:(double)place exactly:(CMTime)time;  // a jump; the main thread's
- (void)_apxRun:(double)speed from:(double)when;     // 0: stops
- (void)_apxSeek:(CMTime)time done:(void (^)(BOOL finished))done;
- (void)_apxDropSeek;                  // one that is not over ends here: whoever waits for it hears so, but later
@end

@interface AVAssetReaderOutput ()
- (NSError *)_apxStart:(CMTimeRange)range;
- (CMSampleBufferRef)_apxCopyNext:(NSError **)error;  // NULL without an error: that was all
- (void)_apxCancel;
@end
@interface AVAssetReader ()
- (CMSampleBufferRef)_apxCopyNextOf:(AVAssetReaderOutput *)output;
@end
@interface AVPlayerItemOutput ()
- (void)_apxGoesTo:(AVPlayerItem *)item;
@end
@interface AVPlayerItemVideoOutput ()
- (void)_apxCame;     // a new picture is there
- (void)_apxFlushed;  // the item stands somewhere else
- (void)_apxLook;     // the item is ready, or another one: whoever waits for a picture gets it on its way
@end

// ---- Players ----
@interface AVPlayer ()
- (float)_apxGain;
- (void)_apxGotReady;                          // the first item has been looked at
- (void)_apxItemChanged:(AVPlayerItem *)item;  // it is ready, has failed, or its end was moved
- (void)_apxItemLeaves:(AVPlayerItem *)item;   // the place where it is: a seek is about to begin
- (void)_apxItem:(AVPlayerItem *)item jumped:(BOOL)over;  // a seek began, or is over
- (void)_apxTake:(AVPlayerItem *)item;         // it belongs to this player from now on; raises when it has another one
- (void)_apxShow:(AVPlayerItem *)item;         // makes it the current one
- (void)_apxNext;                              // the current one was played to its end: a queue goes on
- (void)_apxLayer:(CALayer *)layer added:(BOOL)added;
- (void)_apxSees:(AVPlayerItem *)item;         // there is a new picture
- (void)_apxCoverChanged:(AVPlayerItem *)item; // whether its layers show it
- (BOOL)_apxHasLayers;                         // main thread, as the next one
- (void)_apxLayersChanged;
@end
@interface AVQueuePlayer () {
 @package
  __weak AVPlayerLooper *_looper;
}
- (void)_apxAheadPicture;                      // the next item is ready to be seen
- (void)_apxGo;                                // the first item is the current one
- (void)_apxInsertFirst:(AVPlayerItem *)item;  // until _apxGo it is not played
@end
@interface AVPlayerLooper ()
- (void)_apxPlayed:(AVPlayerItem *)item;  // to its end; it is no longer in the queue
@end
@interface AVPlayerLayer ()
- (void)_apxPlayerChanged;
- (void)_apxMoved;  // it stands somewhere else, began to play or stopped
@end
#endif
