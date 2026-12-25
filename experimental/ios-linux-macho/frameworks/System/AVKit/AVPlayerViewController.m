// The system's player: a film's place, what the app puts over it, and the controls. UNDOCUMENTED, so a guess: how the controls look and what
// VoiceOver calls them. They do not fade away, so that a test finds them whenever it looks.
#import <AVKit/AVKit.h>
#import "../../QuartzCore/QuartzCore_Private.h"
#import "../AVFoundation/AVPlayer_Private.h"

@interface ApxFilmView : UIView
@end
@implementation ApxFilmView
+ (Class)layerClass { return AVPlayerLayer.class; }
@end

// What is not a button lets touches through, to what the app has put over the film.
@interface ApxFilmControls : UIView
@end
@implementation ApxFilmControls
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
  UIView *v = [super hitTest:p withEvent:e];
  return v == self ? nil : v;
}
@end

static NSString *clockText(double seconds) {
  long s = seconds > 0 && seconds < 1e9 ? (long)seconds : 0;
  return s >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", s / 3600, s / 60 % 60, s % 60] : [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}

@implementation AVPlayerViewController {
  ApxFilmView *_film;
  UIView *_overlay;
  ApxFilmControls *_controls;
  UIButton *_close, *_play, *_back, *_forward, *_mute;
  UISlider *_place;
  UILabel *_gone, *_left;
  UIImageView *_broken;
  AVPlayer *_watched;  // whose changes the controls follow
  id _time, _end;
  BOOL _skips, _mutes, _scrubs, _tells;  // whether there is room for them
}
- (void)_apxSetUp {
  _showsPlaybackControls = _allowsPictureInPicturePlayback = _updatesNowPlayingInfoCenter = _allowsVideoFrameAnalysis = YES;
  _videoGravity = AVLayerVideoGravityResizeAspect;
}
- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
  if ((self = [super initWithNibName:nil bundle:nil])) {
    [self _apxSetUp];
    self.modalPresentationStyle = UIModalPresentationFullScreen;
  }
  return self;
}
// UNDOCUMENTED: the names of AVKit's own settings in a storyboard. They are not read: the defaults count.
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    [self _apxSetUp];
    if (![c containsValueForKey:@"UIModalPresentationStyle"]) self.modalPresentationStyle = UIModalPresentationFullScreen;
  }
  return self;
}
- (void)dealloc { [self _apxWatch:nil]; }
- (AVPlayerLayer *)_apxLayer { return (AVPlayerLayer *)_film.layer; }
- (void)setPlayer:(AVPlayer *)player {
  _player = player;
  self._apxLayer.player = player;
  if (!_controls) return;
  [self _apxWatch:player];
  [self _apxShow];  // also that there is none
}
- (void)setVideoGravity:(AVLayerVideoGravity)gravity {
  _videoGravity = [gravity copy];
  self._apxLayer.videoGravity = gravity;
}
- (UIView *)contentOverlayView {
  [self loadViewIfNeeded];
  return _overlay;
}
- (void)setShowsPlaybackControls:(BOOL)shows {
  _showsPlaybackControls = shows;
  _controls.hidden = !shows;
}
- (void)setRequiresLinearPlayback:(BOOL)linear {
  _requiresLinearPlayback = linear;
  if (_controls) [self _apxShow];
}
- (void)setCanStartPictureInPictureAutomaticallyFromInline:(BOOL)can {
  _canStartPictureInPictureAutomaticallyFromInline = can;
  if (can) apx_gap("AVPlayerViewController: picture in picture");
}
- (void)setEntersFullScreenWhenPlaybackBegins:(BOOL)enters {
  _entersFullScreenWhenPlaybackBegins = enters;
  if (enters) apx_gap("AVPlayerViewController: full screen for a player inside another view");
}
- (void)setDelegate:(id<AVPlayerViewControllerDelegate>)delegate {
  _delegate = delegate;
  if (delegate) apx_gap("AVPlayerViewController: its delegate (it is told nothing)");
}
- (void)setPixelBufferAttributes:(NSDictionary *)attributes {
  _pixelBufferAttributes = [attributes copy];
  if (attributes) apx_gap("AVPlayerViewController: pixelBufferAttributes (there are no pictures)");
}
+ (NSSet *)keyPathsForValuesAffectingValueForKey:(NSString *)key {
  return [key isEqual:@"readyForDisplay"] ? [NSSet setWithObject:@"_apxLayer.readyForDisplay"] : [super keyPathsForValuesAffectingValueForKey:key];
}
- (BOOL)isReadyForDisplay { return self._apxLayer.isReadyForDisplay; }
- (CGRect)videoBounds { return self._apxLayer.videoRect; }

// ---- The views ----
- (UIButton *)_apxButton:(NSString *)symbol size:(double)size label:(NSString *)label action:(SEL)action {
  UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
  b.tintColor = UIColor.whiteColor;
  b.accessibilityLabel = label;
  [b setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size] forImageInState:UIControlStateNormal];
  [b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
  [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
  [_controls addSubview:b];
  return b;
}
- (UILabel *)_apxLabel:(NSTextAlignment)alignment {
  UILabel *l = [UILabel new];
  l.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
  l.textColor = UIColor.whiteColor;
  l.textAlignment = alignment;
  [_controls addSubview:l];
  return l;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.blackColor;
  [self willChangeValueForKey:@"_apxLayer"];  // who observes readyForDisplay since before there was a view
  _film = [[ApxFilmView alloc] initWithFrame:self.view.bounds];
  [self didChangeValueForKey:@"_apxLayer"];
  _overlay = [[UIView alloc] initWithFrame:self.view.bounds];
  _controls = [[ApxFilmControls alloc] initWithFrame:self.view.bounds];
  for (UIView *v in @[ _film, _overlay, _controls ]) {
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
  }
  self._apxLayer.videoGravity = _videoGravity;
  self._apxLayer.player = _player;
  _close = [self _apxButton:@"xmark" size:17 label:@"Close" action:@selector(_apxClose)];
  _mute = [self _apxButton:@"speaker.wave.2.fill" size:17 label:@"Mute" action:@selector(_apxMute)];
  _back = [self _apxButton:@"gobackward.10" size:26 label:@"Skip Backward 10 Seconds" action:@selector(_apxBack)];
  _play = [self _apxButton:@"play.fill" size:36 label:@"Play" action:@selector(_apxPlay)];
  _forward = [self _apxButton:@"goforward.10" size:26 label:@"Skip Forward 10 Seconds" action:@selector(_apxForward)];
  _place = [UISlider new];
  _place.minimumTrackTintColor = UIColor.whiteColor;
  _place.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.35];
  _place.accessibilityLabel = @"Current position";
  [_place addTarget:self action:@selector(_apxMove) forControlEvents:UIControlEventValueChanged];
  [_controls addSubview:_place];
  _gone = [self _apxLabel:NSTextAlignmentLeft];
  _left = [self _apxLabel:NSTextAlignmentRight];
  _broken = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.slash"]];
  _broken.tintColor = UIColor.grayColor;
  [_controls addSubview:_broken];
  _controls.hidden = !_showsPlaybackControls;
  [self _apxWatch:_player];
}
- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  [self _apxShow];
}
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  UIEdgeInsets safe = self.view.safeAreaInsets;
  CGRect r = UIEdgeInsetsInsetRect(self.view.bounds, safe);
  double w = r.size.width, h = r.size.height, x = CGRectGetMidX(r), y = CGRectGetMidY(r), bottom = CGRectGetMaxY(r) - 30;
  _close.frame = CGRectMake(r.origin.x + 8, r.origin.y + 4, 44, 44);
  _mute.frame = CGRectMake(CGRectGetMaxX(r) - 52, r.origin.y + 4, 44, 44);
  _play.frame = CGRectMake(x - 30, y - 30, 60, 60);
  _back.frame = CGRectMake(x - 30 - 74, y - 25, 50, 50);
  _forward.frame = CGRectMake(x + 30 + 24, y - 25, 50, 50);
  _broken.center = CGPointMake(x, y);
  _gone.frame = CGRectMake(r.origin.x + 16, bottom, 56, 20);
  _left.frame = CGRectMake(CGRectGetMaxX(r) - 72, bottom, 56, 20);
  _place.frame = CGRectMake(r.origin.x + 76, bottom - 5, MAX(0, w - 152), 30);
  // In a small player only what lies beside the large button, inside the view and not on top of something else.
  _skips = w >= 208 && (w >= 312 || h >= 146);
  _mutes = w >= 164 || h >= 156;
  _tells = w >= 144 && h >= 78 && (w >= 204 || h >= 120) && (!_skips || w >= 352 || h >= 110);
  _scrubs = _tells && h >= 130 && w >= 212;
  [self _apxShow];
}

// ---- What they show ----
- (NSArray *)_apxKeys { return @[ @"timeControlStatus", @"muted", @"currentItem.status" ]; }
- (void)_apxWatch:(AVPlayer *)player {
  if (player == _watched) return;
  for (NSString *key in _watched ? self._apxKeys : @[]) [_watched removeObserver:self forKeyPath:key];
  if (_time) [_watched removeTimeObserver:_time];
  if (_end) [[NSNotificationCenter defaultCenter] removeObserver:_end];
  _time = _end = nil;
  _watched = player;
  if (player) {
    __weak AVPlayerViewController *weak = self;
    for (NSString *key in self._apxKeys) [player addObserver:self forKeyPath:key options:0 context:NULL];
    _time = [player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2) queue:nil usingBlock:^(CMTime t) { [weak _apxShowTime]; }];
    _end = [[NSNotificationCenter defaultCenter] addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:nil queue:nil
                                                         usingBlock:^(NSNotification *n) { [weak _apxEnded:n.object]; }];
    [self _apxShow];
  }
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
  if (object != _watched) return [super observeValueForKeyPath:key ofObject:object change:change context:context];
  __weak AVPlayerViewController *weak = self;
  ApxOnMainNow(^{ [weak _apxShow]; });
}
- (void)_apxShow {
  AVPlayerItem *item = _player.currentItem;
  BOOL failed = item.status == AVPlayerItemStatusFailed, runs = _player.rate != 0, ready = item._apxReady;
  _play.accessibilityLabel = runs ? @"Pause" : @"Play";
  [_play setImage:[UIImage systemImageNamed:runs ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
  _mute.accessibilityLabel = _player.muted ? @"Unmute" : @"Mute";
  [_mute setImage:[UIImage systemImageNamed:_player.muted ? @"speaker.slash.fill" : @"speaker.wave.2.fill"] forState:UIControlStateNormal];
  _play.hidden = !item || failed;
  _mute.hidden = _play.hidden || !_mutes;
  _broken.hidden = !failed;
  _back.hidden = _forward.hidden = !_skips || !ready || CMTIME_IS_INDEFINITE(item.duration) || _requiresLinearPlayback;
  _close.hidden = self.parentViewController || !self.presentingViewController;  // embedded there is nothing to close
  [self _apxShowTime];
}
- (void)_apxShowTime {
  AVPlayerItem *item = _player.currentItem;
  BOOL ready = item._apxReady, live = CMTIME_IS_INDEFINITE(item.duration);
  double length = ready && !live ? CMTimeGetSeconds(item.duration) : 0, now = CMTimeGetSeconds(_player.currentTime);
  int endless = _player.timeControlStatus == AVPlayerTimeControlStatusPlaying;  // `settle` does not wait for the clock of a film that plays
  ApxCAEndless(endless);
  _place.hidden = !_scrubs || !ready || live;
  _place.userInteractionEnabled = !_requiresLinearPlayback;
  _gone.hidden = !_tells || !ready;
  _left.hidden = !_tells || !ready || live;
  _gone.text = live ? @"LIVE" : clockText(now);
  _left.text = [@"-" stringByAppendingString:clockText(ceil(length - floor(now) - 1e-6))];
  _place.maximumValue = length > 0 ? length : 1;
  if (!_place.isTracking) _place.value = now;
  [_place layoutIfNeeded];
  ApxCAEndless(-endless);
}
- (void)_apxEnded:(AVPlayerItem *)item {
  if (item == _player.currentItem && _exitsFullScreenWhenPlaybackEnds && !self.parentViewController && self.presentingViewController)
    [self dismissViewControllerAnimated:YES completion:nil];
}

// ---- What they do ----
- (void)_apxPlay {
  AVPlayerItem *item = _player.currentItem;
  if (_player.rate) [_player pause];
  else if (item && item._apxPlace >= item._apxStop) {  // at its end, or at the one that the app has set: from the beginning again
    AVPlayer *player = _player;
    [player seekToTime:kCMTimeZero completionHandler:^(BOOL finished) { if (finished) [player play]; }];
  } else [_player play];
}
- (void)_apxSkip:(double)seconds {
  double length = CMTimeGetSeconds(_player.currentItem.duration), to = CMTimeGetSeconds(_player.currentTime) + seconds;
  [_player seekToTime:CMTimeMakeWithSeconds(MAX(0, MIN(to, length)), 1000) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}
- (void)_apxBack { [self _apxSkip:-10]; }
- (void)_apxForward { [self _apxSkip:10]; }
- (void)_apxMove { [_player seekToTime:CMTimeMakeWithSeconds(_place.value, 1000)]; }
- (void)_apxMute { _player.muted = !_player.muted; }
- (void)_apxClose {
  [_player pause];
  if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
}
@end
