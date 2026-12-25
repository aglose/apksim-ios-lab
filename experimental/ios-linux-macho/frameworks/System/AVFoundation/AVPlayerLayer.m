// Where a film would be seen. It is as large as the film would be, black, and says why there is nothing in it.
#import "../../QuartzCore/QuartzCore_Private.h"
#import "../../CoreGraphics/CGPrivate.h"
#import "AVPlayer_Private.h"

AVLayerVideoGravity const AVLayerVideoGravityResize = @"AVLayerVideoGravityResize", AVLayerVideoGravityResizeAspect = @"AVLayerVideoGravityResizeAspect",
                          AVLayerVideoGravityResizeAspectFill = @"AVLayerVideoGravityResizeAspectFill";

CGRect AVMakeRectWithAspectRatioInsideRect(CGSize ratio, CGRect r) {
  if (ratio.width <= 0 || ratio.height <= 0) return CGRectMake(CGRectGetMidX(r), CGRectGetMidY(r), 0, 0);
  double scale = MIN(r.size.width / ratio.width, r.size.height / ratio.height);
  double w = ratio.width * scale, h = ratio.height * scale;
  return CGRectMake(r.origin.x + (r.size.width - w) / 2, r.origin.y + (r.size.height - h) / 2, w, h);
}
void ApxMediaNoPictures(void) { apx_gap("AVFoundation: video pictures (no decoder in this build)"); }

@implementation AVPlayerLayer {
  AVPlayer *_player;
  AVLayerVideoGravity _gravity;
  NSString *_film;  // "H.264 1280x720" of the item that is ready, or nil
  CGSize _size;
}
+ (AVPlayerLayer *)playerLayerWithPlayer:(AVPlayer *)player {
  AVPlayerLayer *l = [self layer];
  l.player = player;
  return l;
}
- (instancetype)initWithLayer:(id)layer {
  if ((self = [super initWithLayer:layer]) && [layer isKindOfClass:AVPlayerLayer.class]) {
    AVPlayerLayer *o = layer;
    _player = o->_player;
    _gravity = o->_gravity;
    _film = o->_film;
    _size = o->_size;
    _readyForDisplay = o->_readyForDisplay;
  }
  return self;
}
- (AVPlayer *)player { return _player; }
- (void)setPlayer:(AVPlayer *)player {
  if (player == _player) return;
  [_player _apxLayer:self added:NO];
  _player = player;
  [player _apxLayer:self added:YES];
  ApxOnMainNow(^{ [self _apxPlayerChanged]; });
}
- (AVLayerVideoGravity)videoGravity { return _gravity ?: AVLayerVideoGravityResizeAspect; }
- (void)setVideoGravity:(AVLayerVideoGravity)gravity {
  id<CAAction> action = ApxLayerWillChange(self, @"videoGravity");
  _gravity = [gravity copy];
  ApxLayerDidChange(self, @"videoGravity", action);
}
- (void)_apxPlayerChanged {
  AVPlayerItem *item = _player.currentItem;
  NSString *film = item._apxReady ? item.asset._apxPictureName : nil;
  if (film) ApxMediaNoPictures();
  CGSize size = film ? item.presentationSize : _size;  // the name does not say how a film is turned
  if ((film != _film && ![film isEqual:_film]) || !CGSizeEqualToSize(size, _size)) {
    id<CAAction> action = ApxLayerWillChange(self, @"contents");
    _film = film;
    _size = size;
    ApxLayerDidChange(self, @"contents", action);
  }
  // YES although no picture ever comes: an app shows what waits for this, and takes its spinner away.
  if (_readyForDisplay != (film != nil)) SET_KEY(self, "readyForDisplay", _readyForDisplay = film != nil);
}
- (CGRect)videoRect {
  if (!_film) return CGRectZero;
  CGRect b = self.bounds;
  if ([self.videoGravity isEqual:AVLayerVideoGravityResize]) return b;
  if (![self.videoGravity isEqual:AVLayerVideoGravityResizeAspectFill]) return AVMakeRectWithAspectRatioInsideRect(_size, b);
  if (_size.width <= 0 || _size.height <= 0) return CGRectZero;
  double k = MAX(b.size.width / _size.width, b.size.height / _size.height), w = _size.width * k, h = _size.height * k;
  return CGRectMake(CGRectGetMidX(b) - w / 2, CGRectGetMidY(b) - h / 2, w, h);
}
- (BOOL)_apxHasOwnContent { return _film != nil; }
- (void)_apxDrawContentInCairo:(cairo_t *)cr alpha:(double)alpha {
  CGRect b = self.bounds, r = CGRectIntersection(self.videoRect, b);
  if (!_film || CGRectIsEmpty(r)) return;
  cairo_rectangle(cr, r.origin.x, r.origin.y, r.size.width, r.size.height);
  cairo_clip(cr);
  cairo_set_source_rgba(cr, 0, 0, 0, alpha);
  cairo_paint(cr);
  NSString *text = [@"No video decoder: " stringByAppendingString:_film];
  NSDictionary *how = @{NSFontAttributeName : [UIFont systemFontOfSize:11], NSForegroundColorAttributeName : [UIColor colorWithWhite:0.6 alpha:alpha]};
  CGSize size = [text sizeWithAttributes:how];
  CGContextRef ctx = ApxCGContextCreateWithCairo(cr, self.contentsScale);
  UIGraphicsPushContext(ctx);
  // Below the middle, where controls usually have their large button.
  [text drawAtPoint:CGPointMake(round(CGRectGetMidX(r) - size.width / 2), round(CGRectGetMidY(r) + MIN(r.size.height / 4, 60) - size.height / 2)) withAttributes:how];
  UIGraphicsPopContext();
  CGContextRelease(ctx);
}
@end
