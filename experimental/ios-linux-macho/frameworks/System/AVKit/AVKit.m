#import <AVKit/AVKit.h>
#include "apx.h"

@implementation AVRoutePickerView {
  UIButton *_button;
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxSetUp];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [super initWithCoder:coder])) [self _apxSetUp];
  return self;
}
- (void)_apxSetUp {
  _button = [UIButton buttonWithType:UIButtonTypeSystem];
  [_button setImage:[UIImage systemImageNamed:@"speaker.wave.2"] forState:UIControlStateNormal];
  _button.accessibilityLabel = @"AirPlay";
  _button.frame = self.bounds;
  _button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [_button addTarget:self action:@selector(_apxShow) forControlEvents:UIControlEventTouchUpInside];
  [self addSubview:_button];
}
- (UIColor *)activeTintColor { return _activeTintColor ?: UIColor.systemBlueColor; }
- (void)_apxShow {
  UIViewController *from = self.window.rootViewController;
  while (from.presentedViewController) from = from.presentedViewController;
  if (!from) return;
  id<AVRoutePickerViewDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(routePickerViewWillBeginPresentingRoutes:)]) [d routePickerViewWillBeginPresentingRoutes:self];
  UIAlertController *list = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
  void (^end)(UIAlertAction *) = ^(UIAlertAction *action) {
    if ([d respondsToSelector:@selector(routePickerViewDidEndPresentingRoutes:)]) [d routePickerViewDidEndPresentingRoutes:self];
  };
  [list addAction:[UIAlertAction actionWithTitle:UIDevice.currentDevice.name style:UIAlertActionStyleDefault handler:end]];
  [list addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:end]];
  list.popoverPresentationController.sourceView = self;
  [from presentViewController:list animated:YES completion:nil];
}
@end

@implementation AVPictureInPictureController
+ (BOOL)isPictureInPictureSupported { return NO; }
- (instancetype)initWithPlayerLayer:(AVPlayerLayer *)layer {
  apx_log("AVPictureInPictureController: made on a device that does not support it");
  return nil;
}
- (BOOL)isPictureInPicturePossible { return NO; }
- (BOOL)isPictureInPictureActive { return NO; }
- (BOOL)isPictureInPictureSuspended { return NO; }
- (void)startPictureInPicture { apx_gap("AVPictureInPictureController: startPictureInPicture"); }
- (void)stopPictureInPicture {}
@end
