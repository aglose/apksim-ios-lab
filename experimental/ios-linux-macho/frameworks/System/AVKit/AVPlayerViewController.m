// The system's player: a film's place with a button that closes it.
#import <AVKit/AVKit.h>
#import "../AVFoundation/AVPlayer_Private.h"

@interface ApxFilmView : UIView
@end
@implementation ApxFilmView
+ (Class)layerClass { return AVPlayerLayer.class; }
@end

@implementation AVPlayerViewController {
  ApxFilmView *_film;
  UIView *_overlay;
  UIButton *_close;
}
- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
  if ((self = [super initWithNibName:nil bundle:nil])) {
    _showsPlaybackControls = _allowsPictureInPicturePlayback = YES;
    _videoGravity = AVLayerVideoGravityResizeAspect;
    self.modalPresentationStyle = UIModalPresentationFullScreen;
  }
  return self;
}
- (AVPlayerLayer *)_apxLayer { return (AVPlayerLayer *)_film.layer; }
- (void)setPlayer:(AVPlayer *)player {
  _player = player;
  self._apxLayer.player = player;
}
- (void)setVideoGravity:(AVLayerVideoGravity)gravity {
  _videoGravity = [gravity copy];
  self._apxLayer.videoGravity = gravity;
}
- (UIView *)contentOverlayView {
  [self loadViewIfNeeded];
  return _overlay;
}
+ (NSSet *)keyPathsForValuesAffectingValueForKey:(NSString *)key {
  return [key isEqual:@"readyForDisplay"] ? [NSSet setWithObject:@"_apxLayer.readyForDisplay"] : [super keyPathsForValuesAffectingValueForKey:key];
}
- (BOOL)isReadyForDisplay { return self._apxLayer.isReadyForDisplay; }
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.blackColor;
  _film = [[ApxFilmView alloc] initWithFrame:self.view.bounds];
  _overlay = [[UIView alloc] initWithFrame:self.view.bounds];
  for (UIView *v in @[ _film, _overlay ]) {
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:v];
  }
  self._apxLayer.videoGravity = _videoGravity;
  self._apxLayer.player = _player;
  _close = [UIButton buttonWithType:UIButtonTypeClose];
  _close.tintColor = UIColor.grayColor;
  _close.accessibilityLabel = @"Close";
  _close.frame = CGRectMake(16, 60, 30, 30);
  [_close addTarget:self action:@selector(_apxClose) forControlEvents:UIControlEventTouchUpInside];
  [self.view addSubview:_close];
}
- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  _close.hidden = self.parentViewController || !self.presentingViewController;  // embedded there is nothing to close
}
- (void)_apxClose {
  [_player pause];
  if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
}
@end
