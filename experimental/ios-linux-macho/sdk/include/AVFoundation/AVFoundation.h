#ifndef APX_AVFOUNDATION_H
#define APX_AVFOUNDATION_H
#import <AVFoundation/AVBase.h>
#import <AVFoundation/AVFAudio.h>
NS_ASSUME_NONNULL_BEGIN
// ---- Assets: there is no video decoder. An audio file has its length. ----
typedef NS_ENUM(NSInteger, AVKeyValueStatus) {
  AVKeyValueStatusUnknown,
  AVKeyValueStatusLoading,
  AVKeyValueStatusLoaded,
  AVKeyValueStatusFailed,
  AVKeyValueStatusCancelled,
};
@protocol AVAsynchronousKeyValueLoading
- (AVKeyValueStatus)statusOfValueForKey:(NSString *)key error:(NSError *_Nullable *_Nullable)outError;
- (void)loadValuesAsynchronouslyForKeys:(NSArray<NSString *> *)keys completionHandler:(nullable void (^)(void))handler;
@end
@interface AVAssetTrack : NSObject
@property (nonatomic, readonly) AVMediaType mediaType;
@property (nonatomic, readonly) CGSize naturalSize;
@property (nonatomic, readonly) CGAffineTransform preferredTransform;
@property (nonatomic, readonly) float nominalFrameRate;
@property (nonatomic, readonly) CMTimeRange timeRange;
@end
FOUNDATION_EXPORT NSString *const AVURLAssetPreferPreciseDurationAndTimingKey;
@interface AVAsset : NSObject <NSCopying, AVAsynchronousKeyValueLoading>
+ (instancetype)assetWithURL:(NSURL *)URL;
@property (nonatomic, readonly) CMTime duration;
@property (nonatomic, readonly) NSArray<AVAssetTrack *> *tracks;
- (NSArray<AVAssetTrack *> *)tracksWithMediaType:(AVMediaType)mediaType;
@property (nonatomic, readonly, getter=isPlayable) BOOL playable;
@property (nonatomic, readonly, getter=isReadable) BOOL readable;
@property (nonatomic, readonly, getter=isExportable) BOOL exportable;
@property (nonatomic, readonly) BOOL hasProtectedContent;
- (void)cancelLoading;
@end
@interface AVURLAsset : AVAsset
+ (instancetype)URLAssetWithURL:(NSURL *)URL options:(nullable NSDictionary<NSString *, id> *)options;
- (instancetype)initWithURL:(NSURL *)URL options:(nullable NSDictionary<NSString *, id> *)options;
@property (nonatomic, readonly, copy) NSURL *URL;
@end
typedef NS_ENUM(NSInteger, AVAssetImageGeneratorResult) {
  AVAssetImageGeneratorSucceeded,
  AVAssetImageGeneratorFailed,
  AVAssetImageGeneratorCancelled,
};
typedef void (^AVAssetImageGeneratorCompletionHandler)(CMTime requestedTime, CGImageRef _Nullable image,
                                                       CMTime actualTime, AVAssetImageGeneratorResult result,
                                                       NSError *_Nullable error);
@interface AVAssetImageGenerator : NSObject
+ (instancetype)assetImageGeneratorWithAsset:(AVAsset *)asset;
- (instancetype)initWithAsset:(AVAsset *)asset;
@property (nonatomic, readonly) AVAsset *asset;
@property (nonatomic) BOOL appliesPreferredTrackTransform;
@property (nonatomic) CGSize maximumSize;
@property (nonatomic) CMTime requestedTimeToleranceBefore;
@property (nonatomic) CMTime requestedTimeToleranceAfter;
- (nullable CGImageRef)copyCGImageAtTime:(CMTime)requestedTime
                              actualTime:(nullable CMTime *)actualTime
                                   error:(NSError *_Nullable *_Nullable)outError CF_RETURNS_RETAINED;
- (void)generateCGImagesAsynchronouslyForTimes:(NSArray<NSValue *> *)requestedTimes
                             completionHandler:(AVAssetImageGeneratorCompletionHandler)handler;
- (void)cancelAllCGImageGeneration;
@end

// ---- Playing: every item fails to load ----
typedef NS_ENUM(NSInteger, AVPlayerItemStatus) {
  AVPlayerItemStatusUnknown = 0,
  AVPlayerItemStatusReadyToPlay = 1,
  AVPlayerItemStatusFailed = 2,
};
FOUNDATION_EXPORT NSNotificationName const AVPlayerItemTimeJumpedNotification, AVPlayerItemDidPlayToEndTimeNotification,
    AVPlayerItemFailedToPlayToEndTimeNotification, AVPlayerItemPlaybackStalledNotification,
    AVPlayerItemNewAccessLogEntryNotification, AVPlayerItemNewErrorLogEntryNotification;
FOUNDATION_EXPORT NSString *const AVPlayerItemFailedToPlayToEndTimeErrorKey;
@interface AVPlayerItem : NSObject <NSCopying>
+ (instancetype)playerItemWithURL:(NSURL *)URL;
+ (instancetype)playerItemWithAsset:(AVAsset *)asset;
+ (instancetype)playerItemWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(nullable NSArray<NSString *> *)keys;
- (instancetype)initWithURL:(NSURL *)URL;
- (instancetype)initWithAsset:(AVAsset *)asset;
- (instancetype)initWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(nullable NSArray<NSString *> *)keys;
@property (nonatomic, readonly) AVPlayerItemStatus status;
@property (nonatomic, readonly, nullable) NSError *error;
@property (nonatomic, readonly) AVAsset *asset;
@property (nonatomic, readonly) CMTime duration;
@property (nonatomic, readonly) CGSize presentationSize;
@property (nonatomic, readonly) NSArray<NSValue *> *loadedTimeRanges;
@property (nonatomic, readonly) NSArray<NSValue *> *seekableTimeRanges;
@property (nonatomic, readonly, getter=isPlaybackLikelyToKeepUp) BOOL playbackLikelyToKeepUp;
@property (nonatomic, readonly, getter=isPlaybackBufferFull) BOOL playbackBufferFull;
@property (nonatomic, readonly, getter=isPlaybackBufferEmpty) BOOL playbackBufferEmpty;
- (CMTime)currentTime;
- (void)seekToTime:(CMTime)time completionHandler:(nullable void (^)(BOOL finished))completionHandler;
@end
typedef NS_ENUM(NSInteger, AVPlayerStatus) { AVPlayerStatusUnknown, AVPlayerStatusReadyToPlay, AVPlayerStatusFailed };
typedef NS_ENUM(NSInteger, AVPlayerTimeControlStatus) {
  AVPlayerTimeControlStatusPaused,
  AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate,
  AVPlayerTimeControlStatusPlaying,
};
typedef NS_ENUM(NSInteger, AVPlayerActionAtItemEnd) {
  AVPlayerActionAtItemEndAdvance,
  AVPlayerActionAtItemEndPause,
  AVPlayerActionAtItemEndNone,
};
@interface AVPlayer : NSObject
+ (instancetype)playerWithURL:(NSURL *)URL;
+ (instancetype)playerWithPlayerItem:(nullable AVPlayerItem *)item;
- (instancetype)initWithURL:(NSURL *)URL;
- (instancetype)initWithPlayerItem:(nullable AVPlayerItem *)item;
@property (nonatomic, readonly) AVPlayerStatus status;
@property (nonatomic, readonly, nullable) NSError *error;
@property (nonatomic) float rate;
@property (nonatomic, readonly) AVPlayerTimeControlStatus timeControlStatus;
@property (nonatomic) BOOL automaticallyWaitsToMinimizeStalling;
@property (nonatomic, readonly, nullable) AVPlayerItem *currentItem;
@property (nonatomic) AVPlayerActionAtItemEnd actionAtItemEnd;
@property (nonatomic) float volume;
@property (nonatomic, getter=isMuted) BOOL muted;
@property (nonatomic) BOOL allowsExternalPlayback;
- (void)play;
- (void)pause;
- (void)replaceCurrentItemWithPlayerItem:(nullable AVPlayerItem *)item;
- (CMTime)currentTime;
- (void)seekToTime:(CMTime)time;
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL finished))completionHandler;
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)toleranceBefore toleranceAfter:(CMTime)toleranceAfter;
- (void)seekToTime:(CMTime)time
      toleranceBefore:(CMTime)toleranceBefore
       toleranceAfter:(CMTime)toleranceAfter
    completionHandler:(void (^)(BOOL finished))completionHandler;
- (id)addPeriodicTimeObserverForInterval:(CMTime)interval
                                   queue:(nullable dispatch_queue_t)queue
                              usingBlock:(void (^)(CMTime time))block;
- (id)addBoundaryTimeObserverForTimes:(NSArray<NSValue *> *)times
                                queue:(nullable dispatch_queue_t)queue
                           usingBlock:(void (^)(void))block;
- (void)removeTimeObserver:(id)observer;
@end
@interface AVQueuePlayer : AVPlayer
+ (instancetype)queuePlayerWithItems:(NSArray<AVPlayerItem *> *)items;
- (instancetype)initWithItems:(NSArray<AVPlayerItem *> *)items;
- (NSArray<AVPlayerItem *> *)items;
- (void)advanceToNextItem;
- (BOOL)canInsertItem:(AVPlayerItem *)item afterItem:(nullable AVPlayerItem *)afterItem;
- (void)insertItem:(AVPlayerItem *)item afterItem:(nullable AVPlayerItem *)afterItem;
- (void)removeItem:(AVPlayerItem *)item;
- (void)removeAllItems;
@end
@interface AVPlayerLayer : CALayer
+ (AVPlayerLayer *)playerLayerWithPlayer:(nullable AVPlayer *)player;
@property (nonatomic, nullable) AVPlayer *player;
@property (copy) AVLayerVideoGravity videoGravity;
@property (nonatomic, readonly, getter=isReadyForDisplay) BOOL readyForDisplay;
@property (nonatomic, readonly) CGRect videoRect;
@end

// ---- Capture: a phone without a camera ----
typedef NS_ENUM(NSInteger, AVAuthorizationStatus) {
  AVAuthorizationStatusNotDetermined = 0,
  AVAuthorizationStatusRestricted = 1,
  AVAuthorizationStatusDenied = 2,
  AVAuthorizationStatusAuthorized = 3,
};
typedef NS_ENUM(NSInteger, AVCaptureDevicePosition) {
  AVCaptureDevicePositionUnspecified = 0,
  AVCaptureDevicePositionBack = 1,
  AVCaptureDevicePositionFront = 2,
};
typedef NS_ENUM(NSInteger, AVCaptureFlashMode) { AVCaptureFlashModeOff, AVCaptureFlashModeOn, AVCaptureFlashModeAuto };
typedef NS_ENUM(NSInteger, AVCaptureTorchMode) { AVCaptureTorchModeOff, AVCaptureTorchModeOn, AVCaptureTorchModeAuto };
typedef NS_ENUM(NSInteger, AVCaptureFocusMode) {
  AVCaptureFocusModeLocked,
  AVCaptureFocusModeAutoFocus,
  AVCaptureFocusModeContinuousAutoFocus,
};
typedef NS_ENUM(NSInteger, AVCaptureVideoOrientation) {
  AVCaptureVideoOrientationPortrait = 1,
  AVCaptureVideoOrientationPortraitUpsideDown = 2,
  AVCaptureVideoOrientationLandscapeRight = 3,
  AVCaptureVideoOrientationLandscapeLeft = 4,
};
typedef NSString *AVCaptureDeviceType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVCaptureDeviceType const AVCaptureDeviceTypeBuiltInWideAngleCamera,
    AVCaptureDeviceTypeBuiltInTelephotoCamera, AVCaptureDeviceTypeBuiltInUltraWideCamera,
    AVCaptureDeviceTypeBuiltInDualCamera, AVCaptureDeviceTypeBuiltInTrueDepthCamera,
    AVCaptureDeviceTypeBuiltInMicrophone;
typedef NSString *AVCaptureSessionPreset NS_TYPED_ENUM;
FOUNDATION_EXPORT AVCaptureSessionPreset const AVCaptureSessionPresetPhoto, AVCaptureSessionPresetHigh,
    AVCaptureSessionPresetMedium, AVCaptureSessionPresetLow, AVCaptureSessionPreset640x480,
    AVCaptureSessionPreset1280x720, AVCaptureSessionPreset1920x1080, AVCaptureSessionPreset3840x2160;
typedef NSString *AVMetadataObjectType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMetadataObjectType const AVMetadataObjectTypeQRCode, AVMetadataObjectTypeEAN13Code,
    AVMetadataObjectTypeEAN8Code, AVMetadataObjectTypeUPCECode, AVMetadataObjectTypeCode39Code,
    AVMetadataObjectTypeCode93Code, AVMetadataObjectTypeCode128Code, AVMetadataObjectTypePDF417Code,
    AVMetadataObjectTypeAztecCode, AVMetadataObjectTypeDataMatrixCode, AVMetadataObjectTypeFace;
FOUNDATION_EXPORT NSNotificationName const AVCaptureSessionRuntimeErrorNotification,
    AVCaptureSessionDidStartRunningNotification, AVCaptureSessionDidStopRunningNotification,
    AVCaptureSessionWasInterruptedNotification, AVCaptureSessionInterruptionEndedNotification;
FOUNDATION_EXPORT NSString *const AVCaptureSessionErrorKey;
@interface AVCaptureDevice : NSObject
+ (NSArray<AVCaptureDevice *> *)devices;
+ (NSArray<AVCaptureDevice *> *)devicesWithMediaType:(AVMediaType)mediaType;
+ (nullable AVCaptureDevice *)defaultDeviceWithMediaType:(AVMediaType)mediaType;
+ (nullable AVCaptureDevice *)defaultDeviceWithDeviceType:(AVCaptureDeviceType)deviceType
                                                mediaType:(nullable AVMediaType)mediaType
                                                 position:(AVCaptureDevicePosition)position;
+ (nullable AVCaptureDevice *)deviceWithUniqueID:(NSString *)deviceUniqueID;
+ (AVAuthorizationStatus)authorizationStatusForMediaType:(AVMediaType)mediaType;
+ (void)requestAccessForMediaType:(AVMediaType)mediaType completionHandler:(void (^)(BOOL granted))handler;
@property (nonatomic, readonly) NSString *uniqueID;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) AVCaptureDevicePosition position;
@property (nonatomic, readonly) BOOL hasFlash;
@property (nonatomic, readonly) BOOL hasTorch;
@property (nonatomic) AVCaptureTorchMode torchMode;
@property (nonatomic) AVCaptureFocusMode focusMode;
- (BOOL)hasMediaType:(AVMediaType)mediaType;
- (BOOL)lockForConfiguration:(NSError *_Nullable *_Nullable)outError;
- (void)unlockForConfiguration;
- (BOOL)isTorchModeSupported:(AVCaptureTorchMode)mode;
- (BOOL)isFocusModeSupported:(AVCaptureFocusMode)mode;
@end
@interface AVCaptureDeviceDiscoverySession : NSObject
+ (instancetype)discoverySessionWithDeviceTypes:(NSArray<AVCaptureDeviceType> *)deviceTypes
                                      mediaType:(nullable AVMediaType)mediaType
                                       position:(AVCaptureDevicePosition)position;
@property (nonatomic, readonly) NSArray<AVCaptureDevice *> *devices;
@end
@interface AVCaptureInput : NSObject
@end
@interface AVCaptureDeviceInput : AVCaptureInput
+ (nullable instancetype)deviceInputWithDevice:(AVCaptureDevice *)device error:(NSError *_Nullable *_Nullable)outError;
- (nullable instancetype)initWithDevice:(AVCaptureDevice *)device error:(NSError *_Nullable *_Nullable)outError;
@property (nonatomic, readonly) AVCaptureDevice *device;
@end
@interface AVCaptureConnection : NSObject
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic, readonly, getter=isActive) BOOL active;
@property (nonatomic, readonly, getter=isVideoOrientationSupported) BOOL supportsVideoOrientation;
@property (nonatomic) AVCaptureVideoOrientation videoOrientation;
@end
@interface AVCaptureOutput : NSObject
@property (nonatomic, readonly) NSArray<AVCaptureConnection *> *connections;
- (nullable AVCaptureConnection *)connectionWithMediaType:(AVMediaType)mediaType;
@end
@class AVCaptureVideoDataOutput;
@protocol AVCaptureVideoDataOutputSampleBufferDelegate <NSObject>
@optional
- (void)captureOutput:(AVCaptureOutput *)output
    didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
           fromConnection:(AVCaptureConnection *)connection;
@end
@interface AVCaptureVideoDataOutput : AVCaptureOutput
- (void)setSampleBufferDelegate:(nullable id<AVCaptureVideoDataOutputSampleBufferDelegate>)delegate
                          queue:(nullable dispatch_queue_t)queue;
@property (nonatomic, readonly, nullable) id<AVCaptureVideoDataOutputSampleBufferDelegate> sampleBufferDelegate;
@property (nonatomic, copy, null_resettable) NSDictionary<NSString *, id> *videoSettings;
@property (nonatomic) BOOL alwaysDiscardsLateVideoFrames;
@end
@interface AVMetadataObject : NSObject
@property (readonly) CMTime time;
@property (readonly) CGRect bounds;
@property (readonly) AVMetadataObjectType type;
@end
@interface AVMetadataMachineReadableCodeObject : AVMetadataObject
@property (readonly, nullable) NSString *stringValue;
@end
@protocol AVCaptureMetadataOutputObjectsDelegate <NSObject>
@optional
- (void)captureOutput:(AVCaptureOutput *)output
    didOutputMetadataObjects:(NSArray<__kindof AVMetadataObject *> *)metadataObjects
              fromConnection:(AVCaptureConnection *)connection;
@end
@interface AVCaptureMetadataOutput : AVCaptureOutput
- (void)setMetadataObjectsDelegate:(nullable id<AVCaptureMetadataOutputObjectsDelegate>)delegate
                             queue:(nullable dispatch_queue_t)queue;
@property (nonatomic, readonly) NSArray<AVMetadataObjectType> *availableMetadataObjectTypes;
@property (nonatomic, copy, null_resettable) NSArray<AVMetadataObjectType> *metadataObjectTypes;
@property (nonatomic) CGRect rectOfInterest;
@end
@interface AVCapturePhoto : NSObject
- (nullable NSData *)fileDataRepresentation;
@end
@interface AVCapturePhotoSettings : NSObject
+ (instancetype)photoSettings;
@property (nonatomic) AVCaptureFlashMode flashMode;
@end
@class AVCapturePhotoOutput;
@protocol AVCapturePhotoCaptureDelegate <NSObject>
@optional
- (void)captureOutput:(AVCapturePhotoOutput *)output
    didFinishProcessingPhoto:(AVCapturePhoto *)photo
                       error:(nullable NSError *)error;
@end
@interface AVCapturePhotoOutput : AVCaptureOutput  // capturing raises, as without an active video connection
- (void)capturePhotoWithSettings:(AVCapturePhotoSettings *)settings
                        delegate:(id<AVCapturePhotoCaptureDelegate>)delegate;
@end
@interface AVCaptureSession : NSObject
- (BOOL)canSetSessionPreset:(AVCaptureSessionPreset)preset;
@property (nonatomic, copy) AVCaptureSessionPreset sessionPreset;
@property (nonatomic, readonly) NSArray<__kindof AVCaptureInput *> *inputs;
@property (nonatomic, readonly) NSArray<__kindof AVCaptureOutput *> *outputs;
- (BOOL)canAddInput:(AVCaptureInput *)input;
- (void)addInput:(AVCaptureInput *)input;
- (void)removeInput:(AVCaptureInput *)input;
- (BOOL)canAddOutput:(AVCaptureOutput *)output;
- (void)addOutput:(AVCaptureOutput *)output;
- (void)removeOutput:(AVCaptureOutput *)output;
- (void)beginConfiguration;
- (void)commitConfiguration;
@property (nonatomic, readonly, getter=isRunning) BOOL running;
@property (nonatomic, readonly, getter=isInterrupted) BOOL interrupted;
- (void)startRunning;
- (void)stopRunning;
@end
@interface AVCaptureVideoPreviewLayer : CALayer
+ (instancetype)layerWithSession:(AVCaptureSession *)session;
- (instancetype)initWithSession:(AVCaptureSession *)session;
@property (nonatomic, nullable) AVCaptureSession *session;
@property (copy) AVLayerVideoGravity videoGravity;
@property (nonatomic, readonly, nullable) AVCaptureConnection *connection;
@end
NS_ASSUME_NONNULL_END
#import <AVFoundation/AVConstants.h>
#import <AVFoundation/AVAssetDownloadTask.h>
#endif
