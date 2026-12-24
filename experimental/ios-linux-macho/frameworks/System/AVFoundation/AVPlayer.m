// Video: there is no decoder, so every item ends as a failed one, the way iOS reports a file that it cannot play.
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import "ApxSystem_Private.h"
#import "AudioFile_Private.h"

#define K(type, name) type const name = @ #name;
NSErrorDomain const AVFoundationErrorDomain = @"AVFoundationErrorDomain";
K(NSString *, AVErrorDeviceKey)
K(NSString *, AVErrorTimeKey) K(NSString *, AVErrorMediaTypeKey)
    K(NSString *, AVURLAssetPreferPreciseDurationAndTimingKey) K(NSNotificationName, AVPlayerItemTimeJumpedNotification)
        K(NSNotificationName, AVPlayerItemDidPlayToEndTimeNotification)
            K(NSNotificationName, AVPlayerItemFailedToPlayToEndTimeNotification)
                K(NSNotificationName, AVPlayerItemPlaybackStalledNotification)
                    K(NSNotificationName, AVPlayerItemNewAccessLogEntryNotification)
                        K(NSNotificationName, AVPlayerItemNewErrorLogEntryNotification)
                            K(NSString *, AVPlayerItemFailedToPlayToEndTimeErrorKey)
                                K(AVLayerVideoGravity, AVLayerVideoGravityResize)
                                    K(AVLayerVideoGravity, AVLayerVideoGravityResizeAspect)
                                        K(AVLayerVideoGravity, AVLayerVideoGravityResizeAspectFill) AVMediaType const
    AVMediaTypeVideo = @"vide",
    AVMediaTypeAudio = @"soun", AVMediaTypeText = @"text", AVMediaTypeMetadata = @"meta", AVMediaTypeMuxed = @"muxx";
AVFileType const AVFileTypeQuickTimeMovie = @"com.apple.quicktime-movie", AVFileTypeMPEG4 = @"public.mpeg-4",
                 AVFileTypeAppleM4A = @"com.apple.m4a-audio", AVFileTypeAppleM4V = @"com.apple.m4v-video",
                 AVFileTypeWAVE = @"com.microsoft.waveform-audio",
                 AVFileTypeCoreAudioFormat = @"com.apple.coreaudio-format", AVFileTypeAIFF = @"public.aiff-audio",
                 AVFileTypeMPEGLayer3 = @"public.mp3";

CGRect AVMakeRectWithAspectRatioInsideRect(CGSize ratio, CGRect r) {
  if (ratio.width <= 0 || ratio.height <= 0) return CGRectMake(CGRectGetMidX(r), CGRectGetMidY(r), 0, 0);
  double scale = MIN(r.size.width / ratio.width, r.size.height / ratio.height);
  double w = ratio.width * scale, h = ratio.height * scale;
  return CGRectMake(r.origin.x + (r.size.width - w) / 2, r.origin.y + (r.size.height - h) / 2, w, h);
}
static void gap(void) { apx_gap("AVFoundation: video (nothing decodes it: items, images and exports fail)"); }
static NSError *failure(NSInteger code, NSString *what, NSString *why) {
  return [NSError errorWithDomain:AVFoundationErrorDomain code:code userInfo:@{
    NSLocalizedDescriptionKey : what, NSLocalizedFailureReasonErrorKey : why,
    NSUnderlyingErrorKey : [NSError errorWithDomain:NSOSStatusErrorDomain code:-12909 userInfo:nil]
  }];
}
static NSError *cannotOpen(void) {
  return failure(AVErrorFileFormatNotRecognized, @"Cannot Open", @"This media format is not supported.");
}

// ---- Assets ----
@implementation AVAssetTrack
@end
@implementation AVAsset
+ (instancetype)assetWithURL:(NSURL *)url { return (id)[[AVURLAsset alloc] initWithURL:url options:nil]; }
- (CMTime)duration { return kCMTimeZero; }
- (NSArray *)tracks { return @[]; }
- (NSArray *)tracksWithMediaType:(AVMediaType)type { return @[]; }
- (BOOL)isPlayable { return NO; }
- (BOOL)isReadable { return NO; }
- (BOOL)isExportable { return NO; }
- (BOOL)hasProtectedContent { return NO; }
- (void)cancelLoading {}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (AVKeyValueStatus)statusOfValueForKey:(NSString *)key error:(NSError **)error {
  if (error) *error = nil;
  return AVKeyValueStatusLoaded;
}
- (void)loadValuesAsynchronouslyForKeys:(NSArray *)keys completionHandler:(void (^)(void))handler {
  if (handler) dispatch_async(dispatch_get_global_queue(0, 0), handler);
}
@end
@implementation AVURLAsset {
  ApxAudioInfo _info;
  BOOL _read, _sound;
}
+ (instancetype)URLAssetWithURL:(NSURL *)url options:(NSDictionary *)options {
  return [[self alloc] initWithURL:url options:options];
}
- (instancetype)initWithURL:(NSURL *)url options:(NSDictionary *)options {
  if (!url)
    [NSException raise:NSInvalidArgumentException
                format:@"*** -[AVURLAsset initWithURL:options:]: invalid parameter not satisfying: URL"];
  if ((self = [super init])) _URL = [url copy];
  return self;
}
- (BOOL)sound {  // reads the file the first time; one from the network is not fetched
  @synchronized(self) {
    if (!_read) {
      NSData *data =
          _URL.isFileURL ? [NSData dataWithContentsOfURL:_URL options:NSDataReadingMappedIfSafe error:NULL] : nil;
      _sound = data && !ApxAudioRead(data, &_info);
      _read = YES;
    }
    return _sound;
  }
}
- (CMTime)duration {
  return self.sound ? CMTimeMake(llround(_info.seconds * _info.rate), (int32_t)_info.rate) : kCMTimeZero;
}
- (AVKeyValueStatus)statusOfValueForKey:(NSString *)key error:(NSError **)error {
  BOOL fine = self.sound;
  if (!fine) gap();
  if (error) *error = fine ? nil : cannotOpen();
  return fine ? AVKeyValueStatusLoaded : AVKeyValueStatusFailed;
}
@end
@implementation AVAssetImageGenerator
+ (instancetype)assetImageGeneratorWithAsset:(AVAsset *)asset { return [[self alloc] initWithAsset:asset]; }
- (instancetype)initWithAsset:(AVAsset *)asset {
  if ((self = [super init])) {
    _asset = asset;
    _requestedTimeToleranceBefore = _requestedTimeToleranceAfter = kCMTimePositiveInfinity;
  }
  return self;
}
- (CGImageRef)copyCGImageAtTime:(CMTime)time actualTime:(CMTime *)actual error:(NSError **)error {
  gap();
  if (actual) *actual = kCMTimeInvalid;
  if (error) *error = cannotOpen();
  return NULL;
}
- (void)generateCGImagesAsynchronouslyForTimes:(NSArray<NSValue *> *)times
                             completionHandler:(AVAssetImageGeneratorCompletionHandler)handler {
  gap();
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    for (NSValue *time in times)
      handler(time.CMTimeValue, NULL, kCMTimeInvalid, AVAssetImageGeneratorFailed, cannotOpen());
  });
}
- (void)cancelAllCGImageGeneration {}
@end

// ---- Items ----
@interface AVPlayerItem ()
- (void)apxLoad;
@end
@implementation AVPlayerItem {
  BOOL _loading;
}
+ (instancetype)playerItemWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
+ (instancetype)playerItemWithAsset:(AVAsset *)asset { return [[self alloc] initWithAsset:asset]; }
+ (instancetype)playerItemWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(NSArray *)keys {
  return [[self alloc] initWithAsset:asset];
}
- (instancetype)initWithURL:(NSURL *)url { return [self initWithAsset:[AVAsset assetWithURL:url]]; }
- (instancetype)initWithAsset:(AVAsset *)asset automaticallyLoadedAssetKeys:(NSArray *)keys {
  return [self initWithAsset:asset];
}
- (instancetype)initWithAsset:(AVAsset *)asset {
  if ((self = [super init])) _asset = asset;
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return [[[self class] alloc] initWithAsset:_asset]; }
- (void)apxLoad {  // when it gets to a player
  if (_loading) return;
  _loading = YES;
  gap();
  ApxAfter(0.1, ^{
    [self willChangeValueForKey:@"error"];
    self->_error = cannotOpen();
    [self didChangeValueForKey:@"error"];
    [self willChangeValueForKey:@"status"];
    self->_status = AVPlayerItemStatusFailed;
    [self didChangeValueForKey:@"status"];
  });
}
- (CMTime)duration { return kCMTimeIndefinite; }
- (CGSize)presentationSize { return CGSizeZero; }
- (NSArray *)loadedTimeRanges { return @[]; }
- (NSArray *)seekableTimeRanges { return @[]; }
- (BOOL)isPlaybackLikelyToKeepUp { return NO; }
- (BOOL)isPlaybackBufferFull { return NO; }
- (BOOL)isPlaybackBufferEmpty { return YES; }
- (CMTime)currentTime { return kCMTimeZero; }
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL))done { if (done) ApxOnMain(^{ done(NO); }); }
@end

// ---- Players ----
@implementation AVPlayer
+ (instancetype)playerWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
+ (instancetype)playerWithPlayerItem:(AVPlayerItem *)item { return [[self alloc] initWithPlayerItem:item]; }
- (instancetype)initWithURL:(NSURL *)url { return [self initWithPlayerItem:[AVPlayerItem playerItemWithURL:url]]; }
- (instancetype)init { return [self initWithPlayerItem:nil]; }
- (instancetype)initWithPlayerItem:(AVPlayerItem *)item {
  if ((self = [super init])) {
    _volume = 1;
    _status = AVPlayerStatusReadyToPlay;
    _automaticallyWaitsToMinimizeStalling = _allowsExternalPlayback = YES;
    _actionAtItemEnd = AVPlayerActionAtItemEndPause;
    _currentItem = item;
    [item apxLoad];
  }
  return self;
}
- (void)setRate:(float)rate {
  _rate = rate;
  AVPlayerTimeControlStatus status =
      rate == 0 ? AVPlayerTimeControlStatusPaused : AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate;
  if (status == _timeControlStatus) return;
  [self willChangeValueForKey:@"timeControlStatus"];
  _timeControlStatus = status;
  [self didChangeValueForKey:@"timeControlStatus"];
}
- (void)play { self.rate = 1; }
- (void)pause { self.rate = 0; }
- (void)replaceCurrentItemWithPlayerItem:(AVPlayerItem *)item {
  if (item == _currentItem) return;
  [self willChangeValueForKey:@"currentItem"];
  _currentItem = item;
  [self didChangeValueForKey:@"currentItem"];
  [item apxLoad];
}
- (CMTime)currentTime { return kCMTimeZero; }
- (void)seekToTime:(CMTime)time {}
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL))done { ApxOnMain(^{ done(NO); }); }
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after {}
- (void)seekToTime:(CMTime)time
      toleranceBefore:(CMTime)before
       toleranceAfter:(CMTime)after
    completionHandler:(void (^)(BOOL))done {
  ApxOnMain(^{ done(NO); });
}
// Time never passes in an item that failed, so an observer is a token and nothing else.
- (id)addPeriodicTimeObserverForInterval:(CMTime)interval
                                   queue:(dispatch_queue_t)queue
                              usingBlock:(void (^)(CMTime))block {
  return [NSObject new];
}
- (id)addBoundaryTimeObserverForTimes:(NSArray *)times queue:(dispatch_queue_t)queue usingBlock:(void (^)(void))block {
  return [NSObject new];
}
- (void)removeTimeObserver:(id)observer {}
@end
@implementation AVQueuePlayer {
  NSMutableArray<AVPlayerItem *> *_items;
}
+ (instancetype)queuePlayerWithItems:(NSArray *)items { return [[self alloc] initWithItems:items]; }
- (instancetype)initWithItems:(NSArray *)items {
  if ((self = [super initWithPlayerItem:items.firstObject])) _items = [items mutableCopy];
  return self;
}
- (instancetype)initWithPlayerItem:(AVPlayerItem *)item {
  if ((self = [super initWithPlayerItem:item])) _items = [NSMutableArray arrayWithObjects:item, nil];
  return self;
}
- (NSArray *)items { return [_items copy]; }
- (void)show { [self replaceCurrentItemWithPlayerItem:_items.firstObject]; }
- (void)advanceToNextItem {
  if (_items.count) [_items removeObjectAtIndex:0];
  [self show];
}
- (BOOL)canInsertItem:(AVPlayerItem *)item afterItem:(AVPlayerItem *)after {
  return item && ![_items containsObject:item] && (!after || [_items containsObject:after]);
}
- (void)insertItem:(AVPlayerItem *)item afterItem:(AVPlayerItem *)after {
  if (![self canInsertItem:item afterItem:after])
    [NSException raise:NSInvalidArgumentException
                format:@"An AVPlayerItem cannot be inserted into a player more than once"];
  [_items insertObject:item atIndex:after ? [_items indexOfObject:after] + 1 : _items.count];
  [self show];
}
- (void)removeItem:(AVPlayerItem *)item {
  [_items removeObject:item];
  [self show];
}
- (void)removeAllItems {
  [_items removeAllObjects];
  [self show];
}
@end
@implementation AVPlayerLayer {
  AVLayerVideoGravity _gravity;
}
+ (AVPlayerLayer *)playerLayerWithPlayer:(AVPlayer *)player {
  AVPlayerLayer *l = [self layer];
  l.player = player;
  return l;
}
- (AVLayerVideoGravity)videoGravity { return _gravity ?: AVLayerVideoGravityResizeAspect; }
- (void)setVideoGravity:(AVLayerVideoGravity)gravity { _gravity = [gravity copy]; }
- (BOOL)isReadyForDisplay { return NO; }
- (CGRect)videoRect { return CGRectZero; }
@end

@implementation AVPlayerViewController {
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
- (UIView *)contentOverlayView {
  [self loadViewIfNeeded];
  return _overlay;
}
- (BOOL)isReadyForDisplay { return NO; }
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.blackColor;
  _overlay = [[UIView alloc] initWithFrame:self.view.bounds];
  UIImageView *sign = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.slash"]];
  sign.tintColor = UIColor.grayColor;
  sign.center = CGPointMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds));
  sign.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin |
                          UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
  _overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [self.view addSubview:_overlay];
  [self.view addSubview:sign];
  UIButton *close = [UIButton buttonWithType:UIButtonTypeClose];
  close.tintColor = UIColor.grayColor;
  close.accessibilityLabel = @"Close";
  close.frame = CGRectMake(16, 60, 30, 30);
  [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
  [self.view addSubview:close];
  _close = close;
}
- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  _close.hidden = self.parentViewController || !self.presentingViewController;  // embedded there is nothing to close
}
- (void)close {
  [_player pause];
  if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
}
@end
