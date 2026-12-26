// Players: time passes and everything that depends on it happens. The pictures are Film.m's; nothing is heard.
#import "AVPlayer_Private.h"
#import "Film.h"

#define K(type, name) type const name = @ #name;
NSErrorDomain const AVFoundationErrorDomain = @"AVFoundationErrorDomain";
K(NSString *, AVErrorDeviceKey)
K(NSString *, AVErrorTimeKey)
K(NSString *, AVErrorMediaTypeKey)
K(AVPlayerWaitingReason, AVPlayerWaitingToMinimizeStallsReason)
K(AVPlayerWaitingReason, AVPlayerWaitingWhileEvaluatingBufferingRateReason)
K(AVPlayerWaitingReason, AVPlayerWaitingWithNoItemToPlayReason)
K(AVPlayerWaitingReason, AVPlayerWaitingForCoordinatedPlaybackReason)
K(AVPlayerWaitingReason, AVPlayerWaitingDuringInterstitialEventReason)
K(NSNotificationName, AVPlayerRateDidChangeNotification)
K(NSString *, AVPlayerRateDidChangeReasonKey)
K(NSString *, AVPlayerRateDidChangeOriginatingParticipantKey)
K(AVPlayerRateDidChangeReason, AVPlayerRateDidChangeReasonSetRateCalled)
K(AVPlayerRateDidChangeReason, AVPlayerRateDidChangeReasonSetRateFailed)
K(AVPlayerRateDidChangeReason, AVPlayerRateDidChangeReasonAudioSessionInterrupted)
K(AVPlayerRateDidChangeReason, AVPlayerRateDidChangeReasonAppBackgrounded)

static const double NEAR = 1e-6;    // seconds: a timer that comes this much too early is on time
static const double BETWEEN = 0.01;  // the least time between two events, whatever an app asks for

// ---- Observers of time ----
@interface ApxTimeObserver : NSObject {
 @package
  __weak AVPlayer *_player;
  dispatch_queue_t _queue;
  void (^_periodic)(CMTime);
  void (^_boundary)(void);
  double _interval, _next;     // _next: the multiple of the interval that comes next; NAN when nobody has looked
  NSArray<NSNumber *> *_times;
  CMTime _time;                // what it is told next
  int _pending, _removed;
}
@end
@implementation ApxTimeObserver
- (void)tell:(CMTime)time {
  @synchronized(self) {
    _time = time;
    if (_removed || _pending) return;  // it has not finished with the last one, or not begun: then it gets this time
    _pending = 1;
  }
  dispatch_async(_queue, ^{
    BOOL removed;
    CMTime now;
    @synchronized(self) {
      removed = self->_removed;
      now = self->_time;
    }
    if (!removed && self->_periodic) self->_periodic(now);
    else if (!removed) self->_boundary();
    @synchronized(self) {
      self->_pending = 0;
    }
  });
}
- (void)aimFrom:(double)place speed:(double)speed {
  double n = place / _interval;
  _next = (speed < 0 ? ceil(n - NEAR) - 1 : floor(n + NEAR) + 1) * _interval;
}
@end

// All players that there are, by the numbers that the control command `media` gives them.
@interface ApxPlayerPlace : NSObject {
 @package
  __weak AVPlayer *_player;
  int _number;
}
@end
@implementation ApxPlayerPlace
@end
static NSMutableArray<ApxPlayerPlace *> *gPlayers;  // the main thread's
static __weak AVPlayer *gLast;                      // the one that was started last

@implementation AVPlayer {
  float _rate;
  NSMutableArray<ApxTimeObserver *> *_observers;  // the main thread's, as all that follows
  NSHashTable<CALayer *> *_layers;
  id _event;       // the next thing that time brings
  double _seen;    // the place up to which boundaries were told
  double _hostStart, _hostNext;  // of setRate:time:atHostTime:, else 0. It counts until the clock starts or something else is asked for
  double _running; // how fast the current item was last told to go
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
  return ![key isEqual:@"rate"] && ![key isEqual:@"currentItem"] && [super automaticallyNotifiesObserversForKey:key];
}
+ (instancetype)playerWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
+ (instancetype)playerWithPlayerItem:(AVPlayerItem *)item { return [[self alloc] initWithPlayerItem:item]; }
+ (BOOL)eligibleForHDRPlayback { return NO; }
- (instancetype)initWithURL:(NSURL *)url { return [self initWithPlayerItem:[AVPlayerItem playerItemWithURL:url]]; }
- (instancetype)init { return [self initWithPlayerItem:nil]; }
- (instancetype)initWithPlayerItem:(AVPlayerItem *)item {
  if ((self = [super init])) {
    _volume = _defaultRate = 1;
    _automaticallyWaitsToMinimizeStalling = _allowsExternalPlayback = _preventsDisplaySleepDuringVideoPlayback = YES;
    _appliesMediaSelectionCriteriaAutomatically = YES;
    _actionAtItemEnd = AVPlayerActionAtItemEndPause;
    _audiovisualBackgroundPlaybackPolicy = AVPlayerAudiovisualBackgroundPlaybackPolicyAutomatic;
    _externalPlaybackVideoGravity = AVLayerVideoGravityResizeAspect;
    _observers = [NSMutableArray array];
    _layers = [NSHashTable weakObjectsHashTable];
    if (item) [self _apxTake:item];
    _currentItem = item;
    [item _apxPrepare];
    __weak AVPlayer *weak = self;
    ApxOnMainNow(^{ enlist(weak); });
  }
  return self;
}
- (void)dealloc {
  ApxCancel(_event);
  AVPlayerItem *item = _currentItem;
  if (item) [item _apxRun:0 from:0];
}
static void enlist(AVPlayer *player) {
  static int last;
  if (!gPlayers) {
    gPlayers = [NSMutableArray array];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil
                                                  usingBlock:^(NSNotification *n) {
                                                    for (ApxPlayerPlace *p in [gPlayers copy]) [p->_player _apxBackground];
                                                  }];
  }
  [gPlayers filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(ApxPlayerPlace *p, id more) { return p->_player != nil; }]];
  if (!player) return;
  ApxPlayerPlace *p = [ApxPlayerPlace new];
  p->_player = player;
  p->_number = ++last;
  [gPlayers addObject:p];
}
// UNDOCUMENTED: exactly when. Films stop, sound goes on if the app may play in the background.
- (void)_apxBackground {
  if (_rate == 0) return;
  BOOL film = NO;
  for (CALayer *l in _layers) film |= l.superlayer && [_currentItem.asset _apxPictureName];
  BOOL allowed = [[[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIBackgroundModes"] containsObject:@"audio"];
  if (allowed && _audiovisualBackgroundPlaybackPolicy == AVPlayerAudiovisualBackgroundPlaybackPolicyContinuesIfPossible) return;
  if (allowed && !film && _audiovisualBackgroundPlaybackPolicy == AVPlayerAudiovisualBackgroundPlaybackPolicyAutomatic) return;
  [self _apxRate:0 why:AVPlayerRateDidChangeReasonAppBackgrounded];
}
- (void)_apxLayersChanged {}
- (void)_apxLayer:(CALayer *)layer added:(BOOL)added {
  ApxOnMainNow(^{
    if (added) [self->_layers addObject:layer];
    else [self->_layers removeObject:layer];
    [self _apxLayersChanged];
  });
}
- (BOOL)_apxHasLayers { return _layers.count > 0; }
- (void)_apxSees:(AVPlayerItem *)item {
  if (item != _currentItem) return;
  [self _apxTellLayers];
  if (!item._apxRuns) [self _apxMoveLayers];
}
- (void)_apxCoverChanged:(AVPlayerItem *)item {
  if (item == _currentItem) [self _apxMoveLayers];
}
- (void)_apxMoveLayers {
  for (AVPlayerLayer *l in _layers.allObjects) [l _apxMoved];
}
- (void)_apxTellLayers {
  for (AVPlayerLayer *l in _layers.allObjects) [l _apxPlayerChanged];
}

// ---- The rate, and what comes of it ----
- (float)rate {
  @synchronized(self) {
    return _rate;
  }
}
- (void)_apxRate:(float)rate why:(AVPlayerRateDidChangeReason)why {
  if (isnan(rate)) rate = 0;
  BOOL changed = rate != self.rate;
  if (changed) {
    [self willChangeValueForKey:@"rate"];
    @synchronized(self) {
      _rate = rate;
    }
    [self didChangeValueForKey:@"rate"];
  }
  ApxOnMainNow(^{
    self->_hostStart = self->_hostNext;
    self->_hostNext = 0;
    if (rate) gLast = self;
    if (rate && changed && self->_currentItem) self->_currentItem->_ended = NO;
    [self _apxUpdate];
    if (changed)
      [[NSNotificationCenter defaultCenter] postNotificationName:AVPlayerRateDidChangeNotification object:self
                                                        userInfo:@{AVPlayerRateDidChangeReasonKey : why}];
  });
}
- (void)setRate:(float)rate { [self _apxRate:rate why:AVPlayerRateDidChangeReasonSetRateCalled]; }
- (void)play { self.rate = _defaultRate; }
- (void)pause { self.rate = 0; }
- (void)playImmediatelyAtRate:(float)rate { self.rate = rate; }
- (void)setRate:(float)rate time:(CMTime)time atHostTime:(CMTime)host {
  if (_automaticallyWaitsToMinimizeStalling)
    [NSException raise:NSInvalidArgumentException format:@"*** -[AVPlayer setRate:time:atHostTime:] cannot be used while automaticallyWaitsToMinimizeStalling is YES"];
  ApxOnMainNow(^{
    AVPlayerItem *item = self->_currentItem;
    [self _apxPass];
    [item _apxDropSeek];
    [item _apxRun:0 from:0];
    if (CMTIME_IS_NUMERIC(time)) [item _apxPut:CMTimeGetSeconds(time) exactly:time];
    self->_running = 0;
    self->_hostNext = CMTIME_IS_NUMERIC(host) ? CMTimeGetSeconds(host) : 0;
    [self _apxRate:rate why:AVPlayerRateDidChangeReasonSetRateCalled];
  });
}
- (void)prerollAtRate:(float)rate completionHandler:(void (^)(BOOL))done {
  if (_status != AVPlayerStatusReadyToPlay)
    [NSException raise:NSInvalidArgumentException format:@"AVPlayer cannot service a preroll request until its status is AVPlayerStatusReadyToPlay."];
  if (!done) return;
  BOOL fine = !self.rate && _currentItem._apxReady;
  ApxOnMain(^{ done(fine); });
}
- (void)cancelPendingPrerolls {}
- (void)setActionAtItemEnd:(AVPlayerActionAtItemEnd)action {
  if (action == AVPlayerActionAtItemEndAdvance && ![self isKindOfClass:AVQueuePlayer.class])
    [NSException raise:NSInvalidArgumentException format:@"AVPlayerActionAtItemEndAdvance is for AVQueuePlayer only"];
  _actionAtItemEnd = action;
}
// Makes everything fit the rate and the item. UNDOCUMENTED: the reasons for waiting before an item is ready and after it has failed.
- (void)_apxUpdate {
  AVPlayerItem *item = _currentItem;
  float rate = self.rate;
  AVPlayerTimeControlStatus now = AVPlayerTimeControlStatusPlaying;
  AVPlayerWaitingReason why = nil;
  if (!rate) {
    now = AVPlayerTimeControlStatusPaused;
  } else if (!item._apxReady) {
    now = AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate;
    why = item && item.status == AVPlayerItemStatusUnknown ? AVPlayerWaitingWhileEvaluatingBufferingRateReason : AVPlayerWaitingWithNoItemToPlayReason;
  }
  if (_reasonForWaitingToPlay != why) {
    SET_KEY(self, "reasonForWaitingToPlay", _reasonForWaitingToPlay = why);
    if (self.rate != rate || _currentItem != item) return;  // an observer went on from here
  }
  if (_timeControlStatus != now) {
    SET_KEY(self, "timeControlStatus", _timeControlStatus = now);
    if (self.rate != rate || _currentItem != item) return;  // an observer went on from here
  }
  double run = now == AVPlayerTimeControlStatusPlaying && !item->_sought ? rate : 0;
  BOOL turned = run != _running;
  if (turned && !item->_sought) [self _apxPass];  // a seek has told of it, and stands somewhere else by now
  if (item) [item _apxRun:run from:_hostStart ?: apx_now()];
  if (run) _hostStart = 0;
  _running = run;
  if (turned) {
    [self _apxMoveLayers];
    for (ApxTimeObserver *o in _observers) o->_next = NAN;
    if (item) _seen = item->_place;
    if (item && !item->_seeking) [self _apxTellTime];
  }
  [self _apxPlan];
}
- (void)_apxTellTime {
  CMTime time = _currentItem.currentTime;
  for (ApxTimeObserver *o in [_observers copy]) if (o->_periodic) [o tell:time];
}
// Tells of the boundaries between the place that was looked at last and the present one. A timer does so when it comes; when the main thread
// was busy, or something changes, others have to do it before.
- (void)_apxPass {
  AVPlayerItem *item = _currentItem;
  double speed = _running, from = _seen;
  if (!item || !speed) return;
  double place = item._apxPlace;
  CMTime time = item.currentTime;
  _seen = place;
  for (ApxTimeObserver *o in [_observers copy]) {
    for (NSNumber *n in o->_times) {
      double t = n.doubleValue;
      if (speed > 0 ? t > from + NEAR && t <= place + NEAR : t < from - NEAR && t >= place - NEAR) {
        [o tell:time];
        break;
      }
    }
  }
}
- (void)_apxItemLeaves:(AVPlayerItem *)item {
  if (item == _currentItem) [self _apxPass];
}
// Sets the timer for whatever comes next.
- (void)_apxPlan {
  ApxCancel(_event);
  _event = nil;
  AVPlayerItem *item = _currentItem;
  double speed = _running;
  if (!item || !speed || item->_ended) return;
  double place = item._apxPlace, next = item._apxStop;
  for (ApxTimeObserver *o in _observers) {
    if (o->_periodic) {
      if (isnan(o->_next)) [o aimFrom:place speed:speed];
      if (speed > 0 ? o->_next < next : o->_next > next) next = o->_next;
    }
    for (NSNumber *n in o->_times) {
      double t = n.doubleValue;
      if (speed > 0 ? t > _seen + NEAR && t < next : t < _seen - NEAR && t > next) next = t;
    }
  }
  if (!isfinite(next)) return;
  double wait = MAX(BETWEEN, (next - place) / speed + MAX(0, item->_started - apx_now()));
  __weak AVPlayer *weak = self;
  _event = ApxAfter(wait, ^{ [weak _apxTick]; });
}
- (void)_apxTick {
  _event = nil;
  AVPlayerItem *item = _currentItem;
  double speed = _running;
  if (!item || !speed) return;
  double place = item._apxPlace;
  CMTime time = item.currentTime;
  [self _apxPass];
  for (ApxTimeObserver *o in [_observers copy]) {
    if (o->_periodic && (speed > 0 ? place >= o->_next - NEAR : place <= o->_next + NEAR)) {
      [o tell:time];
      [o aimFrom:place speed:speed];
    }
  }
  double stop = item._apxStop;
  if (speed > 0 ? place >= stop - NEAR : place <= stop + NEAR) [self _apxOver:item forward:speed > 0];
  else [self _apxPlan];
}
// UNDOCUMENTED: that the action comes before the notification. An app that starts again from there needs it that way.
- (void)_apxOver:(AVPlayerItem *)item forward:(BOOL)forward {
  BOOL again = item->_told;  // it was started at its end: it stops, and that is no news
  item->_ended = YES;
  if (forward) item->_told = YES;
  if (!forward || _actionAtItemEnd == AVPlayerActionAtItemEndPause) [self _apxRate:0 why:AVPlayerRateDidChangeReasonSetRateCalled];
  else if (_actionAtItemEnd == AVPlayerActionAtItemEndAdvance) [self _apxNext];
  if (forward && !again) [[NSNotificationCenter defaultCenter] postNotificationName:AVPlayerItemDidPlayToEndTimeNotification object:item];
}

// ---- Items ----
- (void)_apxTake:(AVPlayerItem *)item {
  AVPlayer *other = item->_player;
  if (other && other != self)
    [NSException raise:NSInvalidArgumentException format:@"An AVPlayerItem cannot be associated with more than one instance of AVPlayer"];
  item->_player = self;
}
- (void)_apxGotReady {
  if (_status != AVPlayerStatusUnknown) return;
  SET_KEY(self, "status", _status = AVPlayerStatusReadyToPlay);
}
- (void)_apxItemChanged:(AVPlayerItem *)item {
  if (item != _currentItem) return;
  [self _apxUpdate];
  [self _apxTellLayers];
}
- (void)_apxItem:(AVPlayerItem *)item jumped:(BOOL)over {
  if (item != _currentItem) return;
  _hostStart = 0;
  [self _apxUpdate];
  _seen = item->_place;
  [self _apxMoveLayers];
  if (!over) [self _apxTellTime];
}
- (void)_apxNext {}
- (void)_apxShow:(AVPlayerItem *)item {
  if (item == _currentItem) return;
  if (item) [self _apxTake:item];
  AVPlayerItem *old = _currentItem;
  if (item) item->_ended = NO;
  if (apx_is_main_thread()) {
    [self _apxPass];
    _running = 0;
  }
  SET_KEY(self, "currentItem", _currentItem = item);
  [item _apxPrepare];
  ApxOnMainNow(^{
    [old _apxRun:0 from:0];
    [old _apxDropSeek];
    [old _apxDropScreen];
    if (self->_currentItem != item) return;
    self->_running = self->_hostStart = 0;
    [self _apxUpdate];
    [self _apxTellLayers];
  });
}
- (void)replaceCurrentItemWithPlayerItem:(AVPlayerItem *)item {
  AVPlayerItem *old = _currentItem;
  [self _apxShow:item];
  if (old != item && old) old->_player = nil;
}

// ---- Time ----
- (CMTime)currentTime { return _currentItem ? _currentItem.currentTime : kCMTimeZero; }
- (void)seekToDate:(NSDate *)date {}
- (void)seekToDate:(NSDate *)date completionHandler:(void (^)(BOOL))done { ApxOnMain(^{ done(NO); }); }
- (void)seekToTime:(CMTime)time { [self seekToTime:time completionHandler:^(BOOL finished) {}]; }
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL))done {
  [self seekToTime:time toleranceBefore:kCMTimePositiveInfinity toleranceAfter:kCMTimePositiveInfinity completionHandler:done];
}
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after {
  [self seekToTime:time toleranceBefore:before toleranceAfter:after completionHandler:^(BOOL finished) {}];
}
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after completionHandler:(void (^)(BOOL))done {
  AVPlayerItem *item = _currentItem;
  if (item) [item seekToTime:time toleranceBefore:before toleranceAfter:after completionHandler:done];
  else if (done) ApxOnMain(^{ done(NO); });
}
- (id)_apxObserver:(ApxTimeObserver *)o queue:(dispatch_queue_t)queue {
  o->_player = self;
  o->_queue = queue ?: dispatch_get_main_queue();
  o->_next = NAN;
  ApxOnMainNow(^{
    if (o->_removed) return;
    [self _apxPass];  // what lies behind is no news for this one
    [self->_observers addObject:o];
    if (o->_periodic && self->_currentItem._apxReady) [o tell:self.currentTime];  // UNDOCUMENTED: once at the beginning
    [self _apxPlan];
  });
  return o;
}
- (id)addPeriodicTimeObserverForInterval:(CMTime)interval queue:(dispatch_queue_t)queue usingBlock:(void (^)(CMTime))block {
  if (!block) [NSException raise:NSInvalidArgumentException format:@"*** -[AVPlayer addPeriodicTimeObserverForInterval:queue:usingBlock:]: invalid parameter not satisfying: block"];
  ApxTimeObserver *o = [ApxTimeObserver new];
  o->_periodic = [block copy];
  double seconds = CMTIME_IS_NUMERIC(interval) ? CMTimeGetSeconds(interval) : INFINITY;
  o->_interval = isfinite(seconds) ? MAX(seconds, BETWEEN) : 1e12;
  return [self _apxObserver:o queue:queue];
}
- (id)addBoundaryTimeObserverForTimes:(NSArray *)times queue:(dispatch_queue_t)queue usingBlock:(void (^)(void))block {
  if (!block || !times.count)
    [NSException raise:NSInvalidArgumentException format:@"*** -[AVPlayer addBoundaryTimeObserverForTimes:queue:usingBlock:]: invalid parameter not satisfying: times.count > 0 && block"];
  ApxTimeObserver *o = [ApxTimeObserver new];
  o->_boundary = [block copy];
  NSMutableArray *all = [NSMutableArray array];
  for (NSValue *v in times) if (CMTIME_IS_NUMERIC(v.CMTimeValue)) [all addObject:@(CMTimeGetSeconds(v.CMTimeValue))];
  o->_times = all;
  return [self _apxObserver:o queue:queue];
}
- (void)removeTimeObserver:(id)observer {
  ApxTimeObserver *o = [observer isKindOfClass:ApxTimeObserver.class] ? observer : nil;
  if (!o || (o->_player && o->_player != self))
    [NSException raise:NSInvalidArgumentException format:@"An instance of AVPlayer cannot remove a time observer that was added by a different instance of AVPlayer."];
  @synchronized(o) {
    o->_removed = 1;
  }
  ApxOnMainNow(^{
    [self->_observers removeObject:o];
    [self _apxPlan];
  });
}

// ---- The control command ----
static NSString *stateOf(ApxPlayerPlace *p) {
  AVPlayer *player = p->_player;
  AVPlayerItem *item = player.currentItem;
  NSString *doing = @[ @"paused", @"waiting", @"playing" ][player.timeControlStatus];
  if (!item) return [NSString stringWithFormat:@"%d %@ no item", p->_number, doing];
  NSString *length = CMTIME_IS_NUMERIC(item.duration) ? [NSString stringWithFormat:@"%.2f", CMTimeGetSeconds(item.duration)] : @"?";
  NSString *state = item.status == AVPlayerItemStatusFailed ? [NSString stringWithFormat:@" failed %@ %ld", item.error.domain, (long)item.error.code]
                    : item.status == AVPlayerItemStatusUnknown ? @" loading" : @"";
  NSURL *url = [item.asset isKindOfClass:AVURLAsset.class] ? ((AVURLAsset *)item.asset).URL : nil;
  return [NSString stringWithFormat:@"%d %@ %.2f/%@ rate %g%@ %@", p->_number, doing, CMTimeGetSeconds(item.currentTime), length, player.rate, state,
                                    url.lastPathComponent ?: @"-"];
}
static char *answer(BOOL fine, NSString *text) { return strdup([(fine ? @"" : @"error: ") stringByAppendingString:text].UTF8String); }
char *ApxMediaCommand(int argc, char **argv) {
  enlist(nil);
  int at = 1;
  int number = argc > 1 ? atoi(argv[1]) : 0;
  if (number > 0) at++;
  const char *what = argc > at ? argv[at] : "state";
  if (!strcmp(what, "state") && number <= 0) {
    NSMutableArray *all = [NSMutableArray array];
    for (ApxPlayerPlace *p in gPlayers) [all addObject:stateOf(p)];
    return answer(YES, all.count ? [all componentsJoinedByString:@"; "] : @"no players");
  }
  ApxPlayerPlace *one = nil;  // without a number: the one that was started last, or the last one that there is
  for (ApxPlayerPlace *p in gPlayers) if (number > 0 ? p->_number == number : !one || one->_player != gLast) one = p;
  AVPlayer *player = one ? one->_player : nil;
  if (!player) return answer(NO, number > 0 ? @"there is no player of that number" : @"there are no players");
  if (!strcmp(what, "play")) {
    [player play];
  } else if (!strcmp(what, "pause")) {
    [player pause];
  } else if (!strcmp(what, "seek")) {
    char *end = NULL;
    double to = argc > at + 1 ? strtod(argv[at + 1], &end) : NAN;
    if (!end || *end || !isfinite(to) || to < 0) return answer(NO, @"media [N] seek SECONDS");
    if (player.currentItem.status != AVPlayerItemStatusReadyToPlay) return answer(NO, @"it has nothing to seek in");
    [player seekToTime:CMTimeMakeWithSeconds(to, 1000) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
  } else if (strcmp(what, "state")) {
    return answer(NO, @"media [N] state|play|pause|seek SECONDS");
  }
  return answer(YES, stateOf(one));
}
@end

// ---- Queues ----
@implementation AVQueuePlayer {
  NSMutableArray<AVPlayerItem *> *_items;  // the first one is the current one
}
+ (instancetype)queuePlayerWithItems:(NSArray *)items { return [[self alloc] initWithItems:items]; }
- (instancetype)initWithItems:(NSArray *)items {
  if ((self = [super initWithPlayerItem:items.firstObject])) {
    for (AVPlayerItem *i in items) [self _apxTake:i];
    _items = [items mutableCopy] ?: [NSMutableArray array];
    self.actionAtItemEnd = AVPlayerActionAtItemEndAdvance;
    [self _apxAhead];
  }
  return self;
}
- (instancetype)initWithPlayerItem:(AVPlayerItem *)item { return [self initWithItems:item ? @[ item ] : @[]]; }
- (NSArray *)items {
  @synchronized(_items) {
    return [_items copy];
  }
}
- (void)_apxAhead {  // UNDOCUMENTED: how far ahead a queue loads. Here: the next one.
  NSArray *items = self.items;
  if (items.count > 1) [items[1] _apxPrepare];
  ApxOnMainNow(^{ [self _apxAheadPicture]; });
}
// Its first picture too, when there are layers to show it: nothing is seen of the change from one film to the next then.
- (void)_apxAheadPicture {
  NSArray<AVPlayerItem *> *items = self.items;
  for (NSUInteger i = 2; i < items.count; i++) if (items[i] != self.currentItem) [items[i] _apxDropScreen];
  AVPlayerItem *next = items.count > 1 && self._apxHasLayers ? items[1] : nil;
  if (next._apxReady && next != self.currentItem) [next._apxScreen pictureAt:next._apxPlace patience:0];
}
- (void)_apxItemChanged:(AVPlayerItem *)item {
  [super _apxItemChanged:item];
  [self _apxAheadPicture];
}
- (void)_apxLayersChanged { [self _apxAheadPicture]; }
- (void)_apxForget:(AVPlayerItem *)item {  // it has left the queue, perhaps before it was seen
  item->_player = nil;
  ApxOnMainNow(^{
    if (!item->_player) [item _apxDropScreen];
  });
}
- (void)_apxGo {
  [self _apxShow:self.items.firstObject];
  [self _apxAhead];
}
- (void)_apxDrop:(AVPlayerItem *)item {
  if (!item) return;
  @synchronized(_items) {
    if (![_items containsObject:item]) return;
    [_items removeObject:item];
  }
  [self _apxGo];
  [self _apxForget:item];
}
- (void)replaceCurrentItemWithPlayerItem:(AVPlayerItem *)item {  // UNDOCUMENTED: what becomes of the rest of the queue. Here it stays.
  AVPlayerItem *old = self.currentItem;
  if (item == old) return;
  if (item) [self _apxTake:item];
  @synchronized(_items) {
    if (item) [_items removeObject:item];
    if (old) [_items removeObject:old];
    if (item) [_items insertObject:item atIndex:0];
  }
  [self _apxGo];
  if (old) [self _apxForget:old];
}
- (void)advanceToNextItem { [self _apxDrop:self.items.firstObject]; }
- (void)_apxNext {
  AVPlayerItem *item = self.currentItem;
  [self _apxDrop:item];
  [_looper _apxPlayed:item];
}
- (BOOL)canInsertItem:(AVPlayerItem *)item afterItem:(AVPlayerItem *)after {
  NSArray *items = self.items;
  AVPlayer *other = item ? item->_player : nil;
  return item && (!other || other == self) && ![items containsObject:item] && (!after || [items containsObject:after]);
}
- (void)insertItem:(AVPlayerItem *)item afterItem:(AVPlayerItem *)after {
  if (![self canInsertItem:item afterItem:after])
    [NSException raise:NSInvalidArgumentException format:@"An AVPlayerItem cannot be inserted into a player more than once"];
  [self _apxTake:item];
  @synchronized(_items) {
    [_items insertObject:item atIndex:after ? [_items indexOfObject:after] + 1 : _items.count];
  }
  [self _apxGo];
}
- (void)_apxInsertFirst:(AVPlayerItem *)item {
  [self _apxTake:item];
  @synchronized(_items) {
    [_items insertObject:item atIndex:0];
  }
}
- (void)removeItem:(AVPlayerItem *)item { [self _apxDrop:item]; }
- (void)removeAllItems {
  NSArray *all = self.items;
  @synchronized(_items) {
    [_items removeAllObjects];
  }
  [self _apxGo];
  for (AVPlayerItem *i in all) [self _apxForget:i];
}
@end

// ---- Loops: copies of one item, each of which goes to the end of the queue when it is over ----
@implementation AVPlayerLooper {
  __weak AVQueuePlayer *_player;
  CMTimeRange _range;
  BOOL _disabled;
}
+ (instancetype)playerLooperWithPlayer:(AVQueuePlayer *)player templateItem:(AVPlayerItem *)item timeRange:(CMTimeRange)range {
  return [[self alloc] initWithPlayer:player templateItem:item timeRange:range];
}
+ (instancetype)playerLooperWithPlayer:(AVQueuePlayer *)player templateItem:(AVPlayerItem *)item {
  return [[self alloc] initWithPlayer:player templateItem:item timeRange:kCMTimeRangeInvalid];
}
- (instancetype)initWithPlayer:(AVQueuePlayer *)player templateItem:(AVPlayerItem *)item timeRange:(CMTimeRange)range {
  return [self initWithPlayer:player templateItem:item timeRange:range existingItemsOrdering:AVPlayerLooperItemOrderingLoopingItemsPrecedeExistingItems];
}
- (instancetype)initWithPlayer:(AVQueuePlayer *)player templateItem:(AVPlayerItem *)item timeRange:(CMTimeRange)range
         existingItemsOrdering:(AVPlayerLooperItemOrdering)order {
  if (!player || !item || (CMTIMERANGE_IS_VALID(range) && CMTimeCompare(range.duration, kCMTimeZero) <= 0))
    [NSException raise:NSInvalidArgumentException format:@"*** -[AVPlayerLooper initWithPlayer:templateItem:timeRange:existingItemsOrdering:]: the player, the item and the range have to be valid"];
  if ((self = [super init])) {
    _player = player;
    _range = range;
    _loopingPlayerItems = @[];
    __weak AVPlayerLooper *weak = self;
    [item.asset _apxLoad:^{ ApxOnMain(^{ [weak _apxStart:item order:order]; }); }];
  }
  return self;
}
- (void)_apxRewind:(AVPlayerItem *)item {
  CMTime start = CMTIMERANGE_IS_VALID(_range) ? _range.start : kCMTimeZero;
  [item _apxPut:CMTimeGetSeconds(start) exactly:start];
}
- (void)_apxStart:(AVPlayerItem *)item order:(AVPlayerLooperItemOrdering)order {  // UNDOCUMENTED: how many copies. Here three.
  AVQueuePlayer *player = _player;
  if (_disabled || !player) return;
  AVAsset *asset = item.asset;
  NSError *wrong = asset->_state == AVKeyValueStatusLoaded ? asset->_problem : asset->_error;
  // UNDOCUMENTED: which error a range has that nothing of the film is in. It would be a loop without an end that takes no time.
  if (!wrong && CMTIME_IS_NUMERIC(asset.duration) && CMTimeCompare(CMTIMERANGE_IS_VALID(_range) ? _range.start : kCMTimeZero, asset.duration) >= 0)
    wrong = ApxMediaError(AVErrorUnknown, @"The operation could not be completed", @"There is nothing to loop in the time range.");
  if (wrong) {
    SET_KEY(self, "error", _error = wrong);
    SET_KEY(self, "status", _status = AVPlayerLooperStatusFailed);
    return;
  }
  NSMutableArray *all = [NSMutableArray array];
  for (int i = 0; i < 3; i++) {
    AVPlayerItem *one = [item copy];
    if (CMTIMERANGE_IS_VALID(_range)) one.forwardPlaybackEndTime = CMTimeRangeGetEnd(_range);
    [self _apxRewind:one];
    [all addObject:one];
  }
  SET_KEY(self, "loopingPlayerItems", _loopingPlayerItems = [all copy]);
  player->_looper = self;
  player.actionAtItemEnd = AVPlayerActionAtItemEndAdvance;
  if (order == AVPlayerLooperItemOrderingLoopingItemsFollowExistingItems) {
    for (AVPlayerItem *one in all) [player insertItem:one afterItem:nil];
  } else {
    for (AVPlayerItem *one in all.reverseObjectEnumerator) [player _apxInsertFirst:one];
    [player _apxGo];
  }
  SET_KEY(self, "status", _status = AVPlayerLooperStatusReady);
}
- (void)_apxPlayed:(AVPlayerItem *)item {
  if (_disabled || ![_loopingPlayerItems containsObject:item]) return;
  [self _apxRewind:item];
  AVPlayerItem *last = nil;  // behind the other copies, but before what an app has queued
  for (AVPlayerItem *i in _player.items) if ([_loopingPlayerItems containsObject:i]) last = i;
  [_player insertItem:item afterItem:last];
  SET_KEY(self, "loopCount", _loopCount++);
}
- (void)disableLooping {
  ApxOnMainNow(^{
    if (self->_disabled) return;
    self->_disabled = YES;
    AVQueuePlayer *player = self->_player;
    if (player && player->_looper == self) player->_looper = nil;
    for (AVPlayerItem *i in self->_loopingPlayerItems) if (i != player.currentItem) [player removeItem:i];
    SET_KEY(self, "status", self->_status = AVPlayerLooperStatusCancelled);
  });
}
@end
