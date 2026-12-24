#ifndef APX_AVFAUDIO_H
#define APX_AVFAUDIO_H
#import <AVFoundation/AVBase.h>
#import <CoreAudioTypes/CoreAudioTypes.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const AVFormatIDKey,
    *const AVSampleRateKey, *const AVNumberOfChannelsKey, *const AVLinearPCMBitDepthKey,
                                                              *const AVLinearPCMIsBigEndianKey,
                                                                  *const AVLinearPCMIsFloatKey,
                                                                      *const AVLinearPCMIsNonInterleaved,
                                                                          *const AVEncoderAudioQualityKey,
                                                                              *const AVEncoderBitRateKey;
typedef NS_ENUM(NSInteger, AVAudioQuality) {
  AVAudioQualityMin = 0,
  AVAudioQualityLow = 0x20,
  AVAudioQualityMedium = 0x40,
  AVAudioQualityHigh = 0x60,
  AVAudioQualityMax = 0x7F,
};

// ---- Session ----
typedef NSString *AVAudioSessionCategory NS_TYPED_ENUM NS_SWIFT_NAME(AVAudioSession.Category);
FOUNDATION_EXPORT AVAudioSessionCategory const AVAudioSessionCategoryAmbient, AVAudioSessionCategorySoloAmbient,
    AVAudioSessionCategoryPlayback, AVAudioSessionCategoryRecord, AVAudioSessionCategoryPlayAndRecord,
    AVAudioSessionCategoryMultiRoute;
typedef NSString *AVAudioSessionMode NS_TYPED_ENUM NS_SWIFT_NAME(AVAudioSession.Mode);
FOUNDATION_EXPORT AVAudioSessionMode const AVAudioSessionModeDefault, AVAudioSessionModeVoiceChat,
    AVAudioSessionModeGameChat, AVAudioSessionModeVideoRecording, AVAudioSessionModeMeasurement,
    AVAudioSessionModeMoviePlayback, AVAudioSessionModeVideoChat, AVAudioSessionModeSpokenAudio,
    AVAudioSessionModeVoicePrompt;
typedef NSString *AVAudioSessionPort NS_TYPED_ENUM NS_SWIFT_NAME(AVAudioSession.Port);
FOUNDATION_EXPORT AVAudioSessionPort const AVAudioSessionPortBuiltInMic, AVAudioSessionPortHeadsetMic,
    AVAudioSessionPortLineOut, AVAudioSessionPortHeadphones, AVAudioSessionPortBluetoothA2DP,
    AVAudioSessionPortBuiltInReceiver, AVAudioSessionPortBuiltInSpeaker, AVAudioSessionPortHDMI,
    AVAudioSessionPortAirPlay, AVAudioSessionPortBluetoothLE, AVAudioSessionPortBluetoothHFP;
typedef NS_OPTIONS(NSUInteger, AVAudioSessionCategoryOptions) {
  AVAudioSessionCategoryOptionMixWithOthers = 0x1,
  AVAudioSessionCategoryOptionDuckOthers = 0x2,
  AVAudioSessionCategoryOptionAllowBluetooth = 0x4,
  AVAudioSessionCategoryOptionDefaultToSpeaker = 0x8,
  AVAudioSessionCategoryOptionInterruptSpokenAudioAndMixWithOthers = 0x11,
  AVAudioSessionCategoryOptionAllowBluetoothA2DP = 0x20,
  AVAudioSessionCategoryOptionAllowAirPlay = 0x40,
} NS_SWIFT_NAME(AVAudioSession.CategoryOptions);
typedef NS_OPTIONS(NSUInteger, AVAudioSessionSetActiveOptions) {
  AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation = 1
} NS_SWIFT_NAME(AVAudioSession.SetActiveOptions);
typedef NS_ENUM(NSUInteger, AVAudioSessionPortOverride) {
  AVAudioSessionPortOverrideNone = 0,
  AVAudioSessionPortOverrideSpeaker = 'spkr',
} NS_SWIFT_NAME(AVAudioSession.PortOverride);
typedef NS_ENUM(NSUInteger, AVAudioSessionRecordPermission) {
  AVAudioSessionRecordPermissionUndetermined = 'undt',
  AVAudioSessionRecordPermissionDenied = 'deny',
  AVAudioSessionRecordPermissionGranted = 'grnt',
} NS_SWIFT_NAME(AVAudioSession.RecordPermission);
typedef NS_ENUM(NSUInteger, AVAudioSessionInterruptionType) {
  AVAudioSessionInterruptionTypeBegan = 1,
  AVAudioSessionInterruptionTypeEnded = 0,
} NS_SWIFT_NAME(AVAudioSession.InterruptionType);
typedef NS_OPTIONS(NSUInteger, AVAudioSessionInterruptionOptions) { AVAudioSessionInterruptionOptionShouldResume = 1 }
    NS_SWIFT_NAME(AVAudioSession.InterruptionOptions);
typedef NS_ENUM(NSUInteger, AVAudioSessionRouteChangeReason) {
  AVAudioSessionRouteChangeReasonUnknown = 0,
  AVAudioSessionRouteChangeReasonNewDeviceAvailable = 1,
  AVAudioSessionRouteChangeReasonOldDeviceUnavailable = 2,
  AVAudioSessionRouteChangeReasonCategoryChange = 3,
  AVAudioSessionRouteChangeReasonOverride = 4,
} NS_SWIFT_NAME(AVAudioSession.RouteChangeReason);
FOUNDATION_EXPORT NSNotificationName const AVAudioSessionInterruptionNotification NS_SWIFT_NAME(AVAudioSession.interruptionNotification),
    AVAudioSessionRouteChangeNotification NS_SWIFT_NAME(AVAudioSession.routeChangeNotification), AVAudioSessionMediaServicesWereLostNotification NS_SWIFT_NAME(AVAudioSession.mediaServicesWereLostNotification),
    AVAudioSessionMediaServicesWereResetNotification NS_SWIFT_NAME(AVAudioSession.mediaServicesWereResetNotification), AVAudioSessionSilenceSecondaryAudioHintNotification NS_SWIFT_NAME(AVAudioSession.silenceSecondaryAudioHintNotification);
FOUNDATION_EXPORT NSString *const AVAudioSessionInterruptionTypeKey, *const AVAudioSessionInterruptionOptionKey,
    *const AVAudioSessionRouteChangeReasonKey, *const AVAudioSessionRouteChangePreviousRouteKey;
@interface AVAudioSessionPortDescription : NSObject
@property (readonly) AVAudioSessionPort portType;
@property (readonly) NSString *portName;
@property (readonly) NSString *UID;
@end
@interface AVAudioSessionRouteDescription : NSObject
@property (readonly) NSArray<AVAudioSessionPortDescription *> *inputs;
@property (readonly) NSArray<AVAudioSessionPortDescription *> *outputs;
@end
@interface AVAudioSession : NSObject
+ (AVAudioSession *)sharedInstance;
@property (readonly) AVAudioSessionCategory category;
@property (readonly) AVAudioSessionMode mode;
@property (readonly) AVAudioSessionCategoryOptions categoryOptions;
@property (readonly) NSArray<AVAudioSessionCategory> *availableCategories;
@property (readonly) NSArray<AVAudioSessionMode> *availableModes;
- (BOOL)setCategory:(AVAudioSessionCategory)category error:(NSError **)outError;
- (BOOL)setCategory:(AVAudioSessionCategory)category
        withOptions:(AVAudioSessionCategoryOptions)options
              error:(NSError **)outError NS_SWIFT_NAME(setCategory(_:options:));
- (BOOL)setCategory:(AVAudioSessionCategory)category
               mode:(AVAudioSessionMode)mode
            options:(AVAudioSessionCategoryOptions)options
              error:(NSError **)outError;
- (BOOL)setMode:(AVAudioSessionMode)mode error:(NSError **)outError;
- (BOOL)setActive:(BOOL)active error:(NSError **)outError;
- (BOOL)setActive:(BOOL)active withOptions:(AVAudioSessionSetActiveOptions)options error:(NSError **)outError
    NS_SWIFT_NAME(setActive(_:options:));
- (BOOL)overrideOutputAudioPort:(AVAudioSessionPortOverride)portOverride error:(NSError **)outError;
- (BOOL)setPreferredSampleRate:(double)sampleRate error:(NSError **)outError;
- (BOOL)setPreferredIOBufferDuration:(NSTimeInterval)duration error:(NSError **)outError;
@property (readonly) AVAudioSessionRecordPermission recordPermission;
- (void)requestRecordPermission:(void (^)(BOOL granted))response;
@property (readonly, getter=isOtherAudioPlaying) BOOL otherAudioPlaying;
@property (readonly) BOOL secondaryAudioShouldBeSilencedHint;
@property (readonly) AVAudioSessionRouteDescription *currentRoute;
@property (readonly, nullable) NSArray<AVAudioSessionPortDescription *> *availableInputs;
@property (readonly, getter=isInputAvailable) BOOL inputAvailable;
@property (readonly) float outputVolume;
@property (readonly) double sampleRate;
@property (readonly) double preferredSampleRate;
@property (readonly) NSInteger inputNumberOfChannels;
@property (readonly) NSInteger outputNumberOfChannels;
@property (readonly) NSTimeInterval outputLatency;
@property (readonly) NSTimeInterval IOBufferDuration;
@property (readonly) NSTimeInterval preferredIOBufferDuration;
@end

// ---- Player: silent, in real time ----
@class AVAudioPlayer;
@protocol AVAudioPlayerDelegate <NSObject>
@optional
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag;
- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(nullable NSError *)error;
@end
@interface AVAudioPlayer : NSObject
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url error:(NSError **)outError;
- (nullable instancetype)initWithData:(NSData *)data error:(NSError **)outError;
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url
                                  fileTypeHint:(nullable NSString *)utiString
                                         error:(NSError **)outError;
- (nullable instancetype)initWithData:(NSData *)data
                         fileTypeHint:(nullable NSString *)utiString
                                error:(NSError **)outError;
- (BOOL)prepareToPlay;
- (BOOL)play;
- (BOOL)playAtTime:(NSTimeInterval)time;
- (void)pause;
- (void)stop;
@property (readonly, getter=isPlaying) BOOL playing;
@property (readonly) NSUInteger numberOfChannels;
@property (readonly) NSTimeInterval duration;
@property (weak, nullable) id<AVAudioPlayerDelegate> delegate;
@property (readonly, nullable) NSURL *url;
@property (readonly, nullable) NSData *data;
@property float pan;
@property float volume;
- (void)setVolume:(float)volume fadeDuration:(NSTimeInterval)duration;
@property BOOL enableRate;
@property float rate;
@property NSTimeInterval currentTime;
@property (readonly) NSTimeInterval deviceCurrentTime;
@property NSInteger numberOfLoops;
@property (readonly) NSDictionary<NSString *, id> *settings;
@property (getter=isMeteringEnabled) BOOL meteringEnabled;
- (void)updateMeters;
- (float)peakPowerForChannel:(NSUInteger)channelNumber;
- (float)averagePowerForChannel:(NSUInteger)channelNumber;
@end

// ---- Recorder: refuses to record ----
@class AVAudioRecorder;
@protocol AVAudioRecorderDelegate <NSObject>
@optional
- (void)audioRecorderDidFinishRecording:(AVAudioRecorder *)recorder successfully:(BOOL)flag;
- (void)audioRecorderEncodeErrorDidOccur:(AVAudioRecorder *)recorder error:(nullable NSError *)error;
@end
@interface AVAudioRecorder : NSObject
- (nullable instancetype)initWithURL:(NSURL *)url
                            settings:(NSDictionary<NSString *, id> *)settings
                               error:(NSError **)outError;
- (BOOL)prepareToRecord;
- (BOOL)record;
- (BOOL)recordForDuration:(NSTimeInterval)duration;
- (void)pause;
- (void)stop;
- (BOOL)deleteRecording;
@property (readonly, getter=isRecording) BOOL recording;
@property (readonly) NSURL *url;
@property (readonly) NSDictionary<NSString *, id> *settings;
@property (weak, nullable) id<AVAudioRecorderDelegate> delegate;
@property (readonly) NSTimeInterval currentTime;
@property (getter=isMeteringEnabled) BOOL meteringEnabled;
- (void)updateMeters;
- (float)peakPowerForChannel:(NSUInteger)channelNumber;
- (float)averagePowerForChannel:(NSUInteger)channelNumber;
@end

// ---- Speech: silent, in the time it would take ----
typedef NS_ENUM(NSInteger, AVSpeechBoundary) { AVSpeechBoundaryImmediate, AVSpeechBoundaryWord };
typedef NS_ENUM(NSInteger, AVSpeechSynthesisVoiceQuality) {
  AVSpeechSynthesisVoiceQualityDefault = 1,
  AVSpeechSynthesisVoiceQualityEnhanced,
};
FOUNDATION_EXPORT const float AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceMaximumSpeechRate,
    AVSpeechUtteranceDefaultSpeechRate;
FOUNDATION_EXPORT NSString *const AVSpeechSynthesisVoiceIdentifierAlex;
@interface AVSpeechSynthesisVoice : NSObject <NSSecureCoding>
+ (NSArray<AVSpeechSynthesisVoice *> *)speechVoices;
+ (NSString *)currentLanguageCode;
+ (nullable AVSpeechSynthesisVoice *)voiceWithLanguage:(nullable NSString *)languageCode;
+ (nullable AVSpeechSynthesisVoice *)voiceWithIdentifier:(NSString *)identifier;
@property (readonly) NSString *language;
@property (readonly) NSString *identifier;
@property (readonly) NSString *name;
@property (readonly) AVSpeechSynthesisVoiceQuality quality;
@end
@interface AVSpeechUtterance : NSObject <NSCopying, NSSecureCoding>
+ (instancetype)speechUtteranceWithString:(NSString *)string;
+ (instancetype)speechUtteranceWithAttributedString:(NSAttributedString *)string;
- (instancetype)initWithString:(NSString *)string;
- (instancetype)initWithAttributedString:(NSAttributedString *)string;
@property (nullable) AVSpeechSynthesisVoice *voice;
@property (readonly) NSString *speechString;
@property (readonly) NSAttributedString *attributedSpeechString;
@property float rate;
@property float pitchMultiplier;
@property float volume;
@property NSTimeInterval preUtteranceDelay;
@property NSTimeInterval postUtteranceDelay;
@end
@class AVSpeechSynthesizer;
@protocol AVSpeechSynthesizerDelegate <NSObject>
@optional
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didStartSpeechUtterance:(AVSpeechUtterance *)utterance;
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didFinishSpeechUtterance:(AVSpeechUtterance *)utterance;
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didPauseSpeechUtterance:(AVSpeechUtterance *)utterance;
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didContinueSpeechUtterance:(AVSpeechUtterance *)utterance;
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer didCancelSpeechUtterance:(AVSpeechUtterance *)utterance;
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synthesizer
    willSpeakRangeOfSpeechString:(NSRange)characterRange
                       utterance:(AVSpeechUtterance *)utterance;
@end
@interface AVSpeechSynthesizer : NSObject
@property (weak, nullable) id<AVSpeechSynthesizerDelegate> delegate;
@property (readonly, getter=isSpeaking) BOOL speaking;
@property (readonly, getter=isPaused) BOOL paused;
@property BOOL usesApplicationAudioSession;
- (void)speakUtterance:(AVSpeechUtterance *)utterance;
- (BOOL)stopSpeakingAtBoundary:(AVSpeechBoundary)boundary;
- (BOOL)pauseSpeakingAtBoundary:(AVSpeechBoundary)boundary;
- (BOOL)continueSpeaking;
@end
NS_ASSUME_NONNULL_END
#endif
