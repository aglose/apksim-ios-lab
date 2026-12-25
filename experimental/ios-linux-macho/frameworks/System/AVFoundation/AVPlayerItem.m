// What a player plays. Each item has a clock of its own; the item knows where it is, its player says when it moves.
#import "AVPlayer_Private.h"

#define K(type, name) type const name = @ #name;
K(NSNotificationName, AVPlayerItemTimeJumpedNotification)
K(NSNotificationName, AVPlayerItemDidPlayToEndTimeNotification)
K(NSNotificationName, AVPlayerItemFailedToPlayToEndTimeNotification)
K(NSNotificationName, AVPlayerItemPlaybackStalledNotification)
K(NSNotificationName, AVPlayerItemNewAccessLogEntryNotification)
K(NSNotificationName, AVPlayerItemNewErrorLogEntryNotification)
K(NSString *, AVPlayerItemFailedToPlayToEndTimeErrorKey)

enum { FINE = 1000000000 };              // the timescale of a time between two samples
static const double SEEK_SECONDS = 0.03;  // UNDOCUMENTED: a seek is never over at once; how long it takes depends on the film

@implementation AVPlayerItemTrack
- (instancetype)_initApxWithTrack:(AVAssetTrack *)track {
  if ((self = [super init])) {
    _assetTrack = track;
    _enabled = track.isEnabled;
  }
  return self;
}
- (float)currentVideoFrameRate { return 0; }  // no picture is ever shown
@end

@implementation AVPlayerItem
+ (instancetype)playerItemWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
+ (instancetype)playerItemWithAsset:(AVAsset *)asset { return [[self alloc] initWithAsset:asset]; }
+ (instancetype)playerItemWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(NSArray *)keys {
  return [[self alloc] initWithAsset:asset automaticallyLoadedAssetKeys:keys];
}
- (instancetype)initWithURL:(NSURL *)url { return [self initWithAsset:[AVAsset assetWithURL:url]]; }
- (instancetype)initWithAsset:(AVAsset *)asset {
  return [self initWithAsset:asset automaticallyLoadedAssetKeys:@[ @"duration" ]];
}
- (instancetype)initWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(NSArray *)keys {
  if (!asset)
    [NSException raise:NSInvalidArgumentException format:@"*** -[AVPlayerItem initWithAsset:automaticallyLoadedAssetKeys:]: invalid parameter not satisfying: asset"];
  if ((self = [super init])) {
    _asset = asset;
    _automaticallyLoadedAssetKeys = [keys copy] ?: @[];
    _tracks = @[];
    _duration = kCMTimeIndefinite;
    _loadedTimeRanges = _seekableTimeRanges = @[];
    _playbackBufferEmpty = YES;
    _exact = kCMTimeZero;
    _forwardPlaybackEndTime = _reversePlaybackEndTime = kCMTimeInvalid;
    _audioTimePitchAlgorithm = AVAudioTimePitchAlgorithmTimeDomain;
  }
  return self;
}
- (id)copyWithZone:(NSZone *)zone {  // what an app has set, not how far it got
  AVPlayerItem *i = [[[self class] alloc] initWithAsset:_asset automaticallyLoadedAssetKeys:_automaticallyLoadedAssetKeys];
  i->_forwardPlaybackEndTime = _forwardPlaybackEndTime;
  i->_reversePlaybackEndTime = _reversePlaybackEndTime;
  i->_preferredForwardBufferDuration = _preferredForwardBufferDuration;
  i->_canUseNetworkResourcesForLiveStreamingWhilePaused = _canUseNetworkResourcesForLiveStreamingWhilePaused;
  i->_preferredPeakBitRate = _preferredPeakBitRate;
  i->_preferredPeakBitRateForExpensiveNetworks = _preferredPeakBitRateForExpensiveNetworks;
  i->_preferredMaximumResolution = _preferredMaximumResolution;
  i->_preferredMaximumResolutionForExpensiveNetworks = _preferredMaximumResolutionForExpensiveNetworks;
  i->_audioTimePitchAlgorithm = _audioTimePitchAlgorithm;
  return i;
}

// ---- Getting ready ----
- (void)_apxPrepare {
  @synchronized(self) {
    if (_loading) return;
    _loading = YES;
  }
  AVAsset *asset = _asset;
  __weak AVPlayerItem *weak = self;
  [asset _apxLoad:^{ ApxOnMain(^{ [weak _apxLoaded]; }); }];
}
// UNDOCUMENTED: the order of these. An app that hears of the status finds everything else in place.
#define SET(key, field, value) SET_KEY(self, key, field = value)
- (void)_apxLoaded {
  AVPlayer *player = _player;
  NSError *wrong = _asset->_state == AVKeyValueStatusLoaded ? _asset->_problem : _asset->_error;
  [player _apxGotReady];
  if (wrong) {
    SET("error", _error, wrong);
    SET("status", _status, AVPlayerItemStatusFailed);
    void (^sought)(BOOL) = _sought;
    _sought = nil;
    if (sought) sought(NO);
    [player _apxItemChanged:self];
    return;
  }
  NSMutableArray *tracks = [NSMutableArray array];
  for (AVAssetTrack *t in _asset.tracks) [tracks addObject:[[AVPlayerItemTrack alloc] _initApxWithTrack:t]];
  CMTime length = _asset.duration;
  BOOL known = CMTIME_IS_NUMERIC(length) && length.value > 0;
  NSArray *ranges = known ? @[ [NSValue valueWithCMTimeRange:CMTimeRangeMake(kCMTimeZero, length)] ] : @[];
  SET("tracks", _tracks, tracks);
  SET("duration", _duration, known ? length : kCMTimeIndefinite);
  SET("presentationSize", _presentationSize, _asset._apxPictureSize);
  SET("seekableTimeRanges", _seekableTimeRanges, ranges);
  SET("loadedTimeRanges", _loadedTimeRanges, ranges);
  SET("playbackBufferEmpty", _playbackBufferEmpty, NO);
  SET("playbackBufferFull", _playbackBufferFull, YES);
  SET("playbackLikelyToKeepUp", _playbackLikelyToKeepUp, YES);
  SET("status", _status, AVPlayerItemStatusReadyToPlay);
  if (_sought) {  // a seek that was asked for before
    void (^sought)(BOOL) = _sought;
    _sought = nil;
    [self _apxSeek:_exact done:sought];
  }
  [player _apxItemChanged:self];
}
- (BOOL)_apxReady { return _status == AVPlayerItemStatusReadyToPlay; }
// UNDOCUMENTED: which files play backwards. Here all of them do.
- (BOOL)canPlayFastForward { return self._apxReady; }
- (BOOL)canPlaySlowForward { return self._apxReady; }
- (BOOL)canPlayReverse { return self._apxReady && CMTIME_IS_NUMERIC(_duration); }
- (BOOL)canPlaySlowReverse { return self.canPlayReverse; }
- (BOOL)canPlayFastReverse { return self.canPlayReverse; }
- (BOOL)canStepForward { return self.canPlayReverse && _presentationSize.width > 0; }
- (BOOL)canStepBackward { return self.canStepForward; }

// ---- The clock ----
- (double)_apxFirst {
  return CMTIME_IS_NUMERIC(_reversePlaybackEndTime) ? MAX(0, CMTimeGetSeconds(_reversePlaybackEndTime)) : 0;
}
- (double)_apxEnd { return CMTIME_IS_NUMERIC(_duration) ? CMTimeGetSeconds(_duration) : INFINITY; }
- (double)_apxLast {
  double end = self._apxEnd;
  return CMTIME_IS_NUMERIC(_forwardPlaybackEndTime) ? MAX(0, MIN(end, CMTimeGetSeconds(_forwardPlaybackEndTime))) : end;
}
- (double)_apxPlace {
  @synchronized(self) {
    if (!_speed) return _place;
    double place = _place + MAX(0, apx_now() - _started) * _speed;
    // Who starts behind the end that an app has set plays on to the real one.
    return _speed > 0 ? MIN(place, _place > self._apxLast ? self._apxEnd : self._apxLast) : MAX(place, _place < self._apxFirst ? 0 : self._apxFirst);
  }
}
- (double)_apxStop {  // where it will stop in the direction that it goes in
  @synchronized(self) {
    if (_speed < 0) return _place < self._apxFirst ? 0 : self._apxFirst;
    return _place > self._apxLast ? self._apxEnd : self._apxLast;
  }
}
- (void)_apxPut:(double)place exactly:(CMTime)time {
  @synchronized(self) {
    _place = place;
    _started = apx_now();
    _exact = time;
    _ended = NO;
  }
}
- (void)_apxRun:(double)speed from:(double)when {
  @synchronized(self) {
    if (speed == _speed) return;
    double place = self._apxPlace;
    if (speed) _exact = kCMTimeInvalid;
    else if (isfinite(self._apxEnd) && place == self._apxEnd) _exact = _duration;
    _place = place;
    _started = when;
    _speed = speed;
  }
}
- (CMTime)currentTime {
  @synchronized(self) {
    if (CMTIME_IS_VALID(_exact)) return _exact;
    return CMTimeMakeWithSeconds(self._apxPlace, FINE);
  }
}
- (NSDate *)currentDate { return nil; }
- (void)setForwardPlaybackEndTime:(CMTime)time {
  @synchronized(self) {
    _forwardPlaybackEndTime = time;
  }
  ApxOnMainNow(^{ [self->_player _apxItemChanged:self]; });
}
- (void)setReversePlaybackEndTime:(CMTime)time {
  @synchronized(self) {
    _reversePlaybackEndTime = time;
  }
  ApxOnMainNow(^{ [self->_player _apxItemChanged:self]; });
}

// ---- Seeks ----
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL))done {
  [self seekToTime:time toleranceBefore:kCMTimePositiveInfinity toleranceAfter:kCMTimePositiveInfinity completionHandler:done];
}
// UNDOCUMENTED: where a seek with tolerances ends. Here always at the time that was asked for.
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after completionHandler:(void (^)(BOOL))done {
  if (CMTIME_IS_INVALID(time) || CMTIME_IS_INDEFINITE(time))
    [NSException raise:NSInvalidArgumentException format:@"Seeking is not possible to time {INVALID}"];
  done = [done copy];
  ApxOnMainNow(^{ [self _apxSeek:time done:done ?: ^(BOOL finished) {}]; });
}
- (BOOL)seekToDate:(NSDate *)date completionHandler:(void (^)(BOOL))done { return NO; }  // no file says when it was, and then this is the answer
- (void)cancelPendingSeeks {
  ApxOnMainNow(^{ [self _apxSeekOver:NO]; });
}
- (void)stepByCount:(NSInteger)count {
  double rate = 0;
  for (AVAssetTrack *t in _asset.tracks) rate = MAX(rate, t.nominalFrameRate);
  if (rate > 0 && self._apxReady) [self seekToTime:CMTimeMakeWithSeconds(MAX(0, self._apxPlace + count / rate), FINE) completionHandler:nil];
}
- (void)_apxSeekOver:(BOOL)finished {
  void (^sought)(BOOL) = _sought;
  BOOL moving = _seeking != nil;
  ApxCancel(_seeking);
  _seeking = nil;
  _sought = nil;
  if (moving) [_player _apxItem:self jumped:YES];
  if (sought) sought(finished);
}
- (void)_apxSeek:(CMTime)time done:(void (^)(BOOL))done {
  void (^before)(BOOL) = _sought;
  ApxCancel(_seeking);
  _seeking = nil;
  _sought = nil;
  if (before) ApxOnMain(^{ before(NO); });
  if (_status == AVPlayerItemStatusFailed) {
    ApxOnMain(^{ done(NO); });
    return;
  }
  _sought = done;
  if (CMTimeCompare(time, kCMTimeZero) < 0) time = kCMTimeZero;
  if (!self._apxReady) {  // UNDOCUMENTED: it is done when the item is ready
    _exact = time;
    return;
  }
  double end = self._apxEnd, place = CMTIME_IS_POSITIVE_INFINITY(time) ? end : CMTimeGetSeconds(time);
  if (place >= end) {
    place = end;
    time = _duration;
  }
  if (!isfinite(place)) {  // the end of what has none
    _sought = nil;
    ApxOnMain(^{ done(NO); });
    return;
  }
  [self _apxRun:0 from:0];
  [self _apxPut:place exactly:time];
  __weak AVPlayerItem *weak = self;
  _seeking = ApxAfter(SEEK_SECONDS, ^{ [weak _apxSeekOver:YES]; });
  [_player _apxItem:self jumped:NO];
  [[NSNotificationCenter defaultCenter] postNotificationName:AVPlayerItemTimeJumpedNotification object:self];
}
- (NSString *)description { return [NSString stringWithFormat:@"<%@: %p, asset = %@>", self.class, self, _asset]; }
@end
