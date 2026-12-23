#ifndef APX_AVKIT_H
#define APX_AVKIT_H
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@class AVPlayerViewController;
@protocol AVPlayerViewControllerDelegate <NSObject>
@end
@interface AVPlayerViewController : UIViewController  // black, with a button that closes it
@property (nonatomic, nullable) AVPlayer *player;
@property (nonatomic) BOOL showsPlaybackControls;
@property (nonatomic, copy) AVLayerVideoGravity videoGravity;
@property (nonatomic, readonly, getter=isReadyForDisplay) BOOL readyForDisplay;
@property (nonatomic, readonly, nullable) UIView *contentOverlayView;
@property (nonatomic) BOOL allowsPictureInPicturePlayback;
@property (nonatomic) BOOL entersFullScreenWhenPlaybackBegins;
@property (nonatomic) BOOL exitsFullScreenWhenPlaybackEnds;
@property (nonatomic, weak, nullable) id<AVPlayerViewControllerDelegate> delegate;
@end
NS_ASSUME_NONNULL_END
#endif
