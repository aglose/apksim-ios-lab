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

// The speeds that an app's own menu offers.
@interface AVPlaybackSpeed : NSObject
@property (class, nonatomic, readonly) NSArray<AVPlaybackSpeed *> *systemDefaultSpeeds;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithRate:(float)rate localizedName:(NSString *)localizedName;
@property (nonatomic, readonly) float rate;
@property (nonatomic, readonly) NSString *localizedName, *localizedNumericName;
@end
@interface AVPlayerViewController (ApxSpeeds)  // the controls have no button for them
@property (nonatomic, copy) NSArray<AVPlaybackSpeed *> *speeds;
@property (nonatomic, readonly, nullable) AVPlaybackSpeed *selectedSpeed;
- (void)selectSpeed:(AVPlaybackSpeed *)speed;
@end

// Buttons of the phone that take a picture. There are none here, so the handlers are never called.
typedef NS_ENUM(NSUInteger, AVCaptureEventPhase) { AVCaptureEventPhaseBegan, AVCaptureEventPhaseEnded, AVCaptureEventPhaseCancelled };  // UNDOCUMENTED: the numbers
@interface AVCaptureEvent : NSObject
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, readonly) AVCaptureEventPhase phase;
@property (nonatomic, readonly) BOOL shouldPlaySound;
@end
@interface AVCaptureEventInteraction : NSObject <UIInteraction>
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithEventHandler:(void (^)(AVCaptureEvent *event))handler;
- (instancetype)initWithPrimaryEventHandler:(void (^)(AVCaptureEvent *event))primaryHandler secondaryEventHandler:(void (^)(AVCaptureEvent *event))secondaryHandler;
@property (nonatomic, readwrite, getter=isEnabled) BOOL enabled;
@property (class, nonatomic, readwrite) BOOL defaultCaptureSoundDisabled;
@end

@class AVPictureInPictureController;
@protocol AVPictureInPictureSampleBufferPlaybackDelegate <NSObject>
- (void)pictureInPictureController:(AVPictureInPictureController *)pictureInPictureController setPlaying:(BOOL)playing;
- (CMTimeRange)pictureInPictureControllerTimeRangeForPlayback:(AVPictureInPictureController *)pictureInPictureController;
- (BOOL)pictureInPictureControllerIsPlaybackPaused:(AVPictureInPictureController *)pictureInPictureController;
- (void)pictureInPictureController:(AVPictureInPictureController *)pictureInPictureController didTransitionToRenderSize:(CMVideoDimensions)newRenderSize;
- (void)pictureInPictureController:(AVPictureInPictureController *)pictureInPictureController skipByInterval:(CMTime)skipInterval completionHandler:(void (^)(void))completionHandler;
@optional
- (BOOL)pictureInPictureControllerShouldProhibitBackgroundAudioPlayback:(AVPictureInPictureController *)pictureInPictureController;
@end
@interface AVPictureInPictureVideoCallViewController : UIViewController
@end
NS_SWIFT_NAME(AVPictureInPictureController.ContentSource)
@interface AVPictureInPictureControllerContentSource : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithPlayerLayer:(AVPlayerLayer *)playerLayer;
- (instancetype)initWithSampleBufferDisplayLayer:(AVSampleBufferDisplayLayer *)sampleBufferDisplayLayer playbackDelegate:(id<AVPictureInPictureSampleBufferPlaybackDelegate>)playbackDelegate;
- (instancetype)initWithActiveVideoCallSourceView:(UIView *)sourceView contentViewController:(AVPictureInPictureVideoCallViewController *)contentViewController;
@property (nonatomic, readonly, nullable) AVPlayerLayer *playerLayer;
@property (nonatomic, readonly, nullable) AVSampleBufferDisplayLayer *sampleBufferDisplayLayer;
@property (nonatomic, weak, readonly, nullable) id<AVPictureInPictureSampleBufferPlaybackDelegate> sampleBufferPlaybackDelegate;
@property (nonatomic, weak, readonly, nullable) UIView *activeVideoCallSourceView;
@property (nonatomic, readonly, nullable) AVPictureInPictureVideoCallViewController *activeVideoCallContentViewController;
@end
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
- (nullable instancetype)initWithContentSource:(AVPictureInPictureControllerContentSource *)contentSource;
@property (nonatomic, strong, nullable) AVPictureInPictureControllerContentSource *contentSource;
- (void)invalidatePlaybackState;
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
