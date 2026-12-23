#ifndef APX_AVBASE_H
#define APX_AVBASE_H
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const AVFoundationErrorDomain;
FOUNDATION_EXPORT NSString *const AVErrorDeviceKey, *const AVErrorTimeKey, *const AVErrorMediaTypeKey;
typedef NS_ENUM(NSInteger, AVError) {
  AVErrorUnknown = -11800,
  AVErrorOutOfMemory = -11801,
  AVErrorSessionNotRunning = -11803,
  AVErrorDeviceAlreadyUsedByAnotherSession = -11804,
  AVErrorNoDataCaptured = -11805,
  AVErrorDeviceNotConnected = -11814,
  AVErrorMediaServicesWereReset = -11819,
  AVErrorDecodeFailed = -11821,
  AVErrorFileFormatNotRecognized = -11828,
  AVErrorFileFailedToParse = -11829,
  AVErrorNoImageAtTime = -11832,
  AVErrorDecoderNotFound = -11833,
  AVErrorOperationNotAllowed = -11862,
  AVErrorOperationNotSupportedForAsset = -11838,
  AVErrorDecoderTemporarilyUnavailable = -11839,
  AVErrorContentIsNotAuthorized = -11835,
  AVErrorServerIncorrectlyConfigured = -11850,
  AVErrorApplicationIsNotAuthorizedToUseDevice = -11852,
};
typedef NSString *AVMediaType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMediaType const AVMediaTypeVideo, AVMediaTypeAudio, AVMediaTypeText, AVMediaTypeMetadata,
    AVMediaTypeMuxed;
typedef NSString *AVFileType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVFileType const AVFileTypeQuickTimeMovie, AVFileTypeMPEG4, AVFileTypeAppleM4A, AVFileTypeAppleM4V,
    AVFileTypeWAVE, AVFileTypeCoreAudioFormat, AVFileTypeAIFF, AVFileTypeMPEGLayer3;
typedef NSString *AVLayerVideoGravity NS_TYPED_ENUM;
FOUNDATION_EXPORT AVLayerVideoGravity const AVLayerVideoGravityResize, AVLayerVideoGravityResizeAspect,
    AVLayerVideoGravityResizeAspectFill;
// The largest rectangle of that shape in the middle of the other one.
FOUNDATION_EXPORT CGRect AVMakeRectWithAspectRatioInsideRect(CGSize aspectRatio, CGRect boundingRect);
@interface NSValue (NSValueAVFoundationExtensions)
+ (NSValue *)valueWithCMTime:(CMTime)time;
@property (readonly) CMTime CMTimeValue;
+ (NSValue *)valueWithCMTimeRange:(CMTimeRange)timeRange;
@property (readonly) CMTimeRange CMTimeRangeValue;
@end
NS_ASSUME_NONNULL_END
#endif
