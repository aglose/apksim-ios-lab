#ifndef APX_AVCONSTANTS_H
#define APX_AVCONSTANTS_H
#import <AVFoundation/AVBase.h>
#import <AVFoundation/AVFAudio.h>
// Names without anything behind them here: no camera, no decoder, no other player.
NS_ASSUME_NONNULL_BEGIN
// ---- Capture ----
FOUNDATION_EXPORT AVCaptureDeviceType const AVCaptureDeviceTypeBuiltInDualWideCamera,
    AVCaptureDeviceTypeBuiltInTripleCamera, AVCaptureDeviceTypeBuiltInLiDARDepthCamera,
    AVCaptureDeviceTypeBuiltInDuoCamera, AVCaptureDeviceTypeMicrophone, AVCaptureDeviceTypeExternal,
    AVCaptureDeviceTypeContinuityCamera;
FOUNDATION_EXPORT AVCaptureSessionPreset const AVCaptureSessionPreset352x288, AVCaptureSessionPresetInputPriority,
    AVCaptureSessionPresetiFrame960x540, AVCaptureSessionPresetiFrame1280x720;
FOUNDATION_EXPORT AVMetadataObjectType const AVMetadataObjectTypeCode39Mod43Code,
    AVMetadataObjectTypeInterleaved2of5Code, AVMetadataObjectTypeITF14Code, AVMetadataObjectTypeCodabarCode,
    AVMetadataObjectTypeGS1DataBarCode, AVMetadataObjectTypeGS1DataBarExpandedCode,
    AVMetadataObjectTypeGS1DataBarLimitedCode, AVMetadataObjectTypeMicroQRCode, AVMetadataObjectTypeMicroPDF417Code,
    AVMetadataObjectTypeHumanBody, AVMetadataObjectTypeHumanFullBody, AVMetadataObjectTypeCatBody,
    AVMetadataObjectTypeDogBody, AVMetadataObjectTypeSalientObject;
FOUNDATION_EXPORT NSNotificationName const AVCaptureDeviceWasConnectedNotification,
    AVCaptureDeviceWasDisconnectedNotification, AVCaptureDeviceSubjectAreaDidChangeNotification,
    AVCaptureInputPortFormatDescriptionDidChangeNotification;
FOUNDATION_EXPORT NSString *const AVCaptureSessionInterruptionReasonKey,
    *const AVCaptureSessionInterruptionSystemPressureStateKey;
typedef NSString *AVCaptureSystemPressureLevel NS_TYPED_ENUM;
FOUNDATION_EXPORT AVCaptureSystemPressureLevel const AVCaptureSystemPressureLevelNominal,
    AVCaptureSystemPressureLevelFair, AVCaptureSystemPressureLevelSerious, AVCaptureSystemPressureLevelCritical,
    AVCaptureSystemPressureLevelShutdown;
typedef NSString *AVCaptureReactionType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVCaptureReactionType const AVCaptureReactionTypeThumbsUp, AVCaptureReactionTypeThumbsDown,
    AVCaptureReactionTypeBalloons, AVCaptureReactionTypeHeart, AVCaptureReactionTypeFireworks,
    AVCaptureReactionTypeRain, AVCaptureReactionTypeConfetti, AVCaptureReactionTypeLasers;
// ---- Sound ----
FOUNDATION_EXPORT AVAudioSessionCategory const AVAudioSessionCategoryAudioProcessing;
FOUNDATION_EXPORT AVAudioSessionPort const AVAudioSessionPortLineIn, AVAudioSessionPortUSBAudio,
    AVAudioSessionPortCarAudio, AVAudioSessionPortContinuityMicrophone, AVAudioSessionPortVirtual,
    AVAudioSessionPortPCI, AVAudioSessionPortFireWire, AVAudioSessionPortDisplayPort, AVAudioSessionPortAVB,
    AVAudioSessionPortThunderbolt;
typedef NSString *AVAudioSessionLocation NS_TYPED_ENUM;
FOUNDATION_EXPORT AVAudioSessionLocation const AVAudioSessionLocationUpper, AVAudioSessionLocationLower;
typedef NSString *AVAudioSessionOrientation NS_TYPED_ENUM;
FOUNDATION_EXPORT AVAudioSessionOrientation const AVAudioSessionOrientationTop, AVAudioSessionOrientationBottom,
    AVAudioSessionOrientationFront, AVAudioSessionOrientationBack, AVAudioSessionOrientationLeft,
    AVAudioSessionOrientationRight;
typedef NSString *AVAudioSessionPolarPattern NS_TYPED_ENUM;
FOUNDATION_EXPORT AVAudioSessionPolarPattern const AVAudioSessionPolarPatternOmnidirectional,
    AVAudioSessionPolarPatternCardioid, AVAudioSessionPolarPatternSubcardioid, AVAudioSessionPolarPatternStereo;
FOUNDATION_EXPORT NSNotificationName const AVAudioSessionSpatialPlaybackCapabilitiesChangedNotification,
    AVAudioSessionRenderingModeChangeNotification, AVAudioSessionRenderingCapabilitiesChangeNotification,
    AVAudioEngineConfigurationChangeNotification, AVAudioUnitComponentTagsDidChangeNotification,
    AVAudioApplicationInputMuteStateChangeNotification;
FOUNDATION_EXPORT NSString *const AVAudioSessionInterruptionReasonKey, *const AVAudioSessionInterruptionWasSuspendedKey,
    *const AVAudioSessionSilenceSecondaryAudioHintTypeKey, *const AVAudioSessionSpatialAudioEnabledKey,
    *const AVAudioSessionRenderingModeNewRenderingModeKey, *const AVAudioApplicationMuteStateKey;
FOUNDATION_EXPORT NSString *const AVChannelLayoutKey, *const AVAudioFileTypeKey, *const AVEncoderAudioQualityForVBRKey,
    *const AVEncoderBitRatePerChannelKey, *const AVEncoderBitRateStrategyKey, *const AVEncoderBitDepthHintKey,
    *const AVSampleRateConverterAlgorithmKey, *const AVSampleRateConverterAudioQualityKey;
FOUNDATION_EXPORT NSString *const AVAudioBitRateStrategy_Constant, *const AVAudioBitRateStrategy_LongTermAverage,
    *const AVAudioBitRateStrategy_VariableConstrained, *const AVAudioBitRateStrategy_Variable,
    *const AVSampleRateConverterAlgorithm_Normal, *const AVSampleRateConverterAlgorithm_Mastering,
    *const AVSampleRateConverterAlgorithm_MinimumPhase;
FOUNDATION_EXPORT NSString *const AVAudioUnitTypeOutput, *const AVAudioUnitTypeMusicDevice,
    *const AVAudioUnitTypeMusicEffect, *const AVAudioUnitTypeEffect, *const AVAudioUnitTypeFormatConverter,
    *const AVAudioUnitTypeMixer, *const AVAudioUnitTypePanner, *const AVAudioUnitTypeGenerator,
    *const AVAudioUnitTypeOfflineEffect, *const AVAudioUnitTypeMIDIProcessor, *const AVAudioUnitManufacturerNameApple;
FOUNDATION_EXPORT NSString *const AVSpeechSynthesisIPANotationAttribute;
FOUNDATION_EXPORT NSNotificationName const AVSpeechSynthesisAvailableVoicesDidChangeNotification;
// ---- Files, tracks and settings ----
FOUNDATION_EXPORT AVMediaType const AVMediaTypeClosedCaption, AVMediaTypeSubtitle, AVMediaTypeTimecode,
    AVMediaTypeMetadataObject, AVMediaTypeDepthData, AVMediaTypeHaptic, AVMediaTypeAuxiliaryPicture;
typedef NSString *AVMediaCharacteristic NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMediaCharacteristic const AVMediaCharacteristicVisual, AVMediaCharacteristicAudible,
    AVMediaCharacteristicLegible, AVMediaCharacteristicFrameBased, AVMediaCharacteristicUsesWideGamutColorSpace,
    AVMediaCharacteristicContainsHDRVideo, AVMediaCharacteristicContainsAlphaChannel,
    AVMediaCharacteristicIsMainProgramContent, AVMediaCharacteristicIsAuxiliaryContent,
    AVMediaCharacteristicIsOriginalContent, AVMediaCharacteristicContainsOnlyForcedSubtitles,
    AVMediaCharacteristicTranscribesSpokenDialogForAccessibility,
    AVMediaCharacteristicDescribesMusicAndSoundForAccessibility, AVMediaCharacteristicDescribesVideoForAccessibility,
    AVMediaCharacteristicEnhancesSpeechIntelligibility, AVMediaCharacteristicEasyToRead,
    AVMediaCharacteristicLanguageTranslation, AVMediaCharacteristicDubbedTranslation,
    AVMediaCharacteristicVoiceOverTranslation, AVMediaCharacteristicTactileMinimal,
    AVMediaCharacteristicContainsStereoMultiviewVideo, AVMediaCharacteristicCarriesVideoStereoMetadata;
FOUNDATION_EXPORT AVFileType const AVFileType3GPP, AVFileType3GPP2, AVFileTypeAMR, AVFileTypeAIFC, AVFileTypeSunAU,
    AVFileTypeAC3, AVFileTypeEnhancedAC3, AVFileTypeJPEG, AVFileTypeDNG, AVFileTypeHEIC, AVFileTypeHEIF, AVFileTypeAVCI,
    AVFileTypeTIFF, AVFileTypeAppleiTT, AVFileTypeSCC, AVFileTypeAHAP;
FOUNDATION_EXPORT NSString *const AVStreamingKeyDeliveryContentKeyType,
    *const AVStreamingKeyDeliveryPersistentContentKeyType;
typedef NSString *AVVideoCodecType NS_TYPED_ENUM;
FOUNDATION_EXPORT AVVideoCodecType const AVVideoCodecTypeHEVC, AVVideoCodecTypeHEVCWithAlpha, AVVideoCodecTypeH264,
    AVVideoCodecTypeJPEG, AVVideoCodecTypeAppleProRes4444, AVVideoCodecTypeAppleProRes422,
    AVVideoCodecTypeAppleProRes422HQ, AVVideoCodecTypeAppleProRes422LT, AVVideoCodecTypeAppleProRes422Proxy;
FOUNDATION_EXPORT NSString *const AVVideoCodecH264, *const AVVideoCodecJPEG, *const AVVideoCodecKey,
    *const AVVideoWidthKey, *const AVVideoHeightKey, *const AVVideoPixelAspectRatioKey,
    *const AVVideoPixelAspectRatioHorizontalSpacingKey, *const AVVideoPixelAspectRatioVerticalSpacingKey,
    *const AVVideoCleanApertureKey, *const AVVideoCleanApertureWidthKey, *const AVVideoCleanApertureHeightKey,
    *const AVVideoCleanApertureHorizontalOffsetKey, *const AVVideoCleanApertureVerticalOffsetKey,
    *const AVVideoScalingModeKey, *const AVVideoScalingModeFit, *const AVVideoScalingModeResize,
    *const AVVideoScalingModeResizeAspect, *const AVVideoScalingModeResizeAspectFill, *const AVVideoAllowWideColorKey,
    *const AVVideoColorPropertiesKey, *const AVVideoColorPrimariesKey, *const AVVideoColorPrimaries_ITU_R_709_2,
    *const AVVideoColorPrimaries_SMPTE_C, *const AVVideoColorPrimaries_P3_D65, *const AVVideoColorPrimaries_ITU_R_2020,
    *const AVVideoTransferFunctionKey, *const AVVideoTransferFunction_ITU_R_709_2,
    *const AVVideoTransferFunction_SMPTE_ST_2084_PQ, *const AVVideoTransferFunction_ITU_R_2100_HLG,
    *const AVVideoTransferFunction_Linear, *const AVVideoTransferFunction_IEC_sRGB, *const AVVideoYCbCrMatrixKey,
    *const AVVideoYCbCrMatrix_ITU_R_709_2, *const AVVideoYCbCrMatrix_ITU_R_601_4, *const AVVideoYCbCrMatrix_ITU_R_2020,
    *const AVVideoCompressionPropertiesKey, *const AVVideoAverageBitRateKey, *const AVVideoQualityKey,
    *const AVVideoMaxKeyFrameIntervalKey, *const AVVideoMaxKeyFrameIntervalDurationKey,
    *const AVVideoAllowFrameReorderingKey, *const AVVideoExpectedSourceFrameRateKey,
    *const AVVideoAverageNonDroppableFrameRateKey, *const AVVideoAppleProRAWBitDepthKey, *const AVVideoProfileLevelKey,
    *const AVVideoProfileLevelH264Baseline30, *const AVVideoProfileLevelH264Baseline31,
    *const AVVideoProfileLevelH264Baseline41, *const AVVideoProfileLevelH264BaselineAutoLevel,
    *const AVVideoProfileLevelH264Main30, *const AVVideoProfileLevelH264Main31, *const AVVideoProfileLevelH264Main32,
    *const AVVideoProfileLevelH264Main41, *const AVVideoProfileLevelH264MainAutoLevel,
    *const AVVideoProfileLevelH264High40, *const AVVideoProfileLevelH264High41,
    *const AVVideoProfileLevelH264HighAutoLevel, *const AVVideoH264EntropyModeKey, *const AVVideoH264EntropyModeCAVLC,
    *const AVVideoH264EntropyModeCABAC;
FOUNDATION_EXPORT NSString *const AVAssetExportPresetLowQuality, *const AVAssetExportPresetMediumQuality,
    *const AVAssetExportPresetHighestQuality, *const AVAssetExportPresetHEVCHighestQuality,
    *const AVAssetExportPresetHEVCHighestQualityWithAlpha, *const AVAssetExportPreset640x480,
    *const AVAssetExportPreset960x540, *const AVAssetExportPreset1280x720, *const AVAssetExportPreset1920x1080,
    *const AVAssetExportPreset3840x2160, *const AVAssetExportPresetHEVC1920x1080,
    *const AVAssetExportPresetHEVC1920x1080WithAlpha, *const AVAssetExportPresetHEVC3840x2160,
    *const AVAssetExportPresetHEVC3840x2160WithAlpha, *const AVAssetExportPresetHEVC7680x4320,
    *const AVAssetExportPresetAppleM4A, *const AVAssetExportPresetAppleProRes422LPCM,
    *const AVAssetExportPresetAppleProRes4444LPCM, *const AVAssetExportPresetPassthrough;
FOUNDATION_EXPORT NSString *const AVURLAssetHTTPCookiesKey, *const AVURLAssetHTTPUserAgentKey,
    *const AVURLAssetOverrideMIMETypeKey, *const AVURLAssetPrimarySessionIdentifierKey,
    *const AVURLAssetReferenceRestrictionsKey, *const AVURLAssetAllowsCellularAccessKey,
    *const AVURLAssetAllowsExpensiveNetworkAccessKey, *const AVURLAssetAllowsConstrainedNetworkAccessKey,
    *const AVURLAssetShouldSupportAliasDataReferencesKey, *const AVURLAssetURLRequestAttributionKey;
FOUNDATION_EXPORT NSNotificationName const AVAssetDurationDidChangeNotification,
    AVAssetContainsFragmentsDidChangeNotification, AVAssetWasDefragmentedNotification,
    AVAssetChapterMetadataGroupsDidChangeNotification, AVAssetMediaSelectionGroupsDidChangeNotification;
FOUNDATION_EXPORT NSString *const AVAssetImageGeneratorApertureModeCleanAperture,
    *const AVAssetImageGeneratorApertureModeProductionAperture, *const AVAssetImageGeneratorApertureModeEncodedPixels;
FOUNDATION_EXPORT NSString *const AVErrorRecordingSuccessfullyFinishedKey, *const AVErrorFileSizeKey,
    *const AVErrorFileTypeKey, *const AVErrorMediaSubTypeKey, *const AVErrorDiscontinuityFlagsKey,
    *const AVErrorPersistentTrackIDKey, *const AVErrorPresentationTimeStampKey;
FOUNDATION_EXPORT NSErrorDomain const AVKitErrorDomain;
// ---- Playback ----
FOUNDATION_EXPORT NSString *const AVPlayerWaitingToMinimizeStallsReason,
    *const AVPlayerWaitingWhileEvaluatingBufferingRateReason, *const AVPlayerWaitingWithNoItemToPlayReason,
    *const AVPlayerWaitingForCoordinatedPlaybackReason, *const AVPlayerWaitingDuringInterstitialEventReason,
    *const AVPlayerRateDidChangeReasonKey, *const AVPlayerRateDidChangeOriginatingParticipantKey,
    *const AVPlayerRateDidChangeReasonSetRateCalled, *const AVPlayerRateDidChangeReasonSetRateFailed,
    *const AVPlayerRateDidChangeReasonAudioSessionInterrupted, *const AVPlayerRateDidChangeReasonAppBackgrounded,
    *const AVPlayerItemTimeJumpedOriginatingParticipantKey, *const AVPlayerItemTrackVideoFieldModeDeinterlaceFields;
FOUNDATION_EXPORT NSNotificationName const AVPlayerRateDidChangeNotification,
    AVPlayerEligibleForHDRPlaybackDidChangeNotification, AVPlayerAvailableHDRModesDidChangeNotification,
    AVPlayerItemRecommendedTimeOffsetFromLiveDidChangeNotification, AVPlayerItemMediaSelectionDidChangeNotification;
typedef NSString *AVAudioTimePitchAlgorithm NS_TYPED_ENUM;
FOUNDATION_EXPORT AVAudioTimePitchAlgorithm const AVAudioTimePitchAlgorithmLowQualityZeroLatency,
    AVAudioTimePitchAlgorithmTimeDomain, AVAudioTimePitchAlgorithmSpectral, AVAudioTimePitchAlgorithmVarispeed;
FOUNDATION_EXPORT NSString *const AVContentKeySystemFairPlayStreaming, *const AVContentKeySystemClearKey,
    *const AVContentKeySystemAuthorizationToken;
FOUNDATION_EXPORT NSNotificationName const AVSampleBufferDisplayLayerFailedToDecodeNotification,
    AVSampleBufferDisplayLayerRequiresFlushToResumeDecodingDidChangeNotification,
    AVRouteDetectorMultipleRoutesDetectedDidChangeNotification;
FOUNDATION_EXPORT NSString *const AVSampleBufferDisplayLayerFailedToDecodeNotificationErrorKey;
// ---- Metadata ----
typedef NSString *AVMetadataKeySpace NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMetadataKeySpace const AVMetadataKeySpaceCommon, AVMetadataKeySpaceiTunes, AVMetadataKeySpaceID3,
    AVMetadataKeySpaceIcy, AVMetadataKeySpaceQuickTimeMetadata, AVMetadataKeySpaceQuickTimeUserData,
    AVMetadataKeySpaceISOUserData, AVMetadataKeySpaceHLSDateRange, AVMetadataKeySpaceAudioFile;
typedef NSString *AVMetadataFormat NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMetadataFormat const AVMetadataFormatID3Metadata, AVMetadataFormatiTunesMetadata,
    AVMetadataFormatQuickTimeMetadata, AVMetadataFormatQuickTimeUserData, AVMetadataFormatISOUserData,
    AVMetadataFormatHLSMetadata, AVMetadataFormatUnknown;
typedef NSString *AVMetadataKey NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMetadataKey const AVMetadataCommonKeyTitle, AVMetadataCommonKeyCreator, AVMetadataCommonKeySubject,
    AVMetadataCommonKeyDescription, AVMetadataCommonKeyPublisher, AVMetadataCommonKeyContributor,
    AVMetadataCommonKeyCreationDate, AVMetadataCommonKeyLastModifiedDate, AVMetadataCommonKeyType,
    AVMetadataCommonKeyFormat, AVMetadataCommonKeyIdentifier, AVMetadataCommonKeySource, AVMetadataCommonKeyLanguage,
    AVMetadataCommonKeyRelation, AVMetadataCommonKeyLocation, AVMetadataCommonKeyCopyrights,
    AVMetadataCommonKeyAlbumName, AVMetadataCommonKeyAuthor, AVMetadataCommonKeyArtist, AVMetadataCommonKeyArtwork,
    AVMetadataCommonKeyMake, AVMetadataCommonKeyModel, AVMetadataCommonKeySoftware,
    AVMetadataCommonKeyAccessibilityDescription;
typedef NSString *AVMetadataIdentifier NS_TYPED_ENUM;
FOUNDATION_EXPORT AVMetadataIdentifier const AVMetadataCommonIdentifierTitle, AVMetadataCommonIdentifierCreator,
    AVMetadataCommonIdentifierSubject, AVMetadataCommonIdentifierDescription, AVMetadataCommonIdentifierPublisher,
    AVMetadataCommonIdentifierContributor, AVMetadataCommonIdentifierCreationDate,
    AVMetadataCommonIdentifierLastModifiedDate, AVMetadataCommonIdentifierType, AVMetadataCommonIdentifierFormat,
    AVMetadataCommonIdentifierAssetIdentifier, AVMetadataCommonIdentifierSource, AVMetadataCommonIdentifierLanguage,
    AVMetadataCommonIdentifierRelation, AVMetadataCommonIdentifierLocation, AVMetadataCommonIdentifierCopyrights,
    AVMetadataCommonIdentifierAlbumName, AVMetadataCommonIdentifierAuthor, AVMetadataCommonIdentifierArtist,
    AVMetadataCommonIdentifierArtwork, AVMetadataCommonIdentifierMake, AVMetadataCommonIdentifierModel,
    AVMetadataCommonIdentifierSoftware, AVMetadataCommonIdentifierAccessibilityDescription;
// ---- Numbers ----
FOUNDATION_EXPORT const float AVCaptureMaxAvailableTorchLevel, AVCaptureLensPositionCurrent, AVCaptureISOCurrent,
    AVCaptureExposureTargetBiasCurrent;
FOUNDATION_EXPORT const CMTime AVCaptureExposureDurationCurrent;
typedef struct {
  float redGain, greenGain, blueGain;
} AVCaptureWhiteBalanceGains;
FOUNDATION_EXPORT const AVCaptureWhiteBalanceGains AVCaptureWhiteBalanceGainsCurrent;
FOUNDATION_EXPORT const CFTimeInterval AVCoreAnimationBeginTimeAtZero;
NS_ASSUME_NONNULL_END
#endif
