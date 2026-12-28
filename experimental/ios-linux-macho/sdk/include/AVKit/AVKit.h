#ifndef APX_AVKIT_H
#define APX_AVKIT_H
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@class AVPlayerViewController;
@protocol AVPlayerViewControllerDelegate <NSObject>
@optional
- (void)playerViewController:(AVPlayerViewController *)playerViewController
    willBeginFullScreenPresentationWithAnimationCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator;
- (void)playerViewController:(AVPlayerViewController *)playerViewController
    willEndFullScreenPresentationWithAnimationCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator;
- (void)playerViewController:(AVPlayerViewController *)playerViewController
    restoreUserInterfaceForFullScreenExitWithCompletionHandler:(void (^)(BOOL restored))completionHandler;
// Never called, as there is no picture in picture here.
- (BOOL)playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart:(AVPlayerViewController *)playerViewController;
- (void)playerViewControllerWillStartPictureInPicture:(AVPlayerViewController *)playerViewController;
- (void)playerViewControllerDidStartPictureInPicture:(AVPlayerViewController *)playerViewController;
- (void)playerViewController:(AVPlayerViewController *)playerViewController failedToStartPictureInPictureWithError:(NSError *)error;
- (void)playerViewControllerWillStopPictureInPicture:(AVPlayerViewController *)playerViewController;
- (void)playerViewControllerDidStopPictureInPicture:(AVPlayerViewController *)playerViewController;
- (void)playerViewController:(AVPlayerViewController *)playerViewController
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL restored))completionHandler;
@end
@interface AVPlayerViewController : UIViewController  // with controls; the film itself is black
@property (nonatomic, nullable) AVPlayer *player;
@property (nonatomic) BOOL showsPlaybackControls;
@property (nonatomic, copy) AVLayerVideoGravity videoGravity;
@property (nonatomic, readonly, getter=isReadyForDisplay) BOOL readyForDisplay;
@property (nonatomic, readonly, nullable) UIView *contentOverlayView;
@property (nonatomic) BOOL allowsPictureInPicturePlayback;
@property (nonatomic) BOOL entersFullScreenWhenPlaybackBegins;
@property (nonatomic) BOOL exitsFullScreenWhenPlaybackEnds;
@property (nonatomic) BOOL requiresLinearPlayback;
@property (nonatomic) BOOL updatesNowPlayingInfoCenter;
@property (nonatomic) BOOL canStartPictureInPictureAutomaticallyFromInline;
@property (nonatomic) BOOL allowsVideoFrameAnalysis API_AVAILABLE(ios(16.0));
@property (nonatomic, readonly) CGRect videoBounds;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pixelBufferAttributes;
@property (nonatomic, weak, nullable) id<AVPlayerViewControllerDelegate> delegate;
@end
@class AVRoutePickerView;
NS_SWIFT_UI_ACTOR
@protocol AVRoutePickerViewDelegate <NSObject>
@optional
- (void)routePickerViewWillBeginPresentingRoutes:(AVRoutePickerView *)routePickerView;
- (void)routePickerViewDidEndPresentingRoutes:(AVRoutePickerView *)routePickerView;
@end
// The runner has one route, the phone itself, and the list that a tap shows says so.
NS_SWIFT_UI_ACTOR
@interface AVRoutePickerView : UIView
@property (nonatomic, nullable, weak) id<AVRoutePickerViewDelegate> delegate;
@property (nonatomic, strong, null_resettable) UIColor *activeTintColor;
@property (nonatomic) BOOL prioritizesVideoDevices;
@end

@class AVPictureInPictureController;
NS_SWIFT_UI_ACTOR
@protocol AVPictureInPictureControllerDelegate <NSObject>
@optional
- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController *)pictureInPictureController;
- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)pictureInPictureController;
- (void)pictureInPictureController:(AVPictureInPictureController *)pictureInPictureController failedToStartPictureInPictureWithError:(NSError *)error;
- (void)pictureInPictureControllerWillStopPictureInPicture:(AVPictureInPictureController *)pictureInPictureController;
- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)pictureInPictureController;
- (void)pictureInPictureController:(AVPictureInPictureController *)pictureInPictureController
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL restored))completionHandler;
@end
// Not supported, as on the devices for which +isPictureInPictureSupported says so.
@interface AVPictureInPictureController : NSObject
@property (class, nonatomic, readonly, getter=isPictureInPictureSupported) BOOL pictureInPictureSupported;
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlayerLayer:(AVPlayerLayer *)playerLayer;
@property (nonatomic, readonly, nullable) AVPlayerLayer *playerLayer;
@property (nonatomic, weak, nullable) id<AVPictureInPictureControllerDelegate> delegate;
- (void)startPictureInPicture;
- (void)stopPictureInPicture;
@property (nonatomic, readonly, getter=isPictureInPicturePossible) BOOL pictureInPicturePossible;
@property (nonatomic, readonly, getter=isPictureInPictureActive) BOOL pictureInPictureActive;
@property (nonatomic, readonly, getter=isPictureInPictureSuspended) BOOL pictureInPictureSuspended;
@property (nonatomic) BOOL canStartPictureInPictureAutomaticallyFromInline, requiresLinearPlayback;
@end
NS_ASSUME_NONNULL_END
#endif
