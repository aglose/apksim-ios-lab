// Where films come from: a server that gives parts, the app itself, a station without an end. And what files say in words.
#import "Clips.h"

static NSString *asked(void) { return [NSString stringWithContentsOfURL:remote(@"asked") encoding:NSUTF8StringEncoding error:NULL]; }

void check_ranges(void) {
  NSHTTPCookie *cookie = [NSHTTPCookie cookieWithProperties:@{NSHTTPCookieName : @"a", NSHTTPCookieValue : @"b", NSHTTPCookieDomain : @"127.0.0.1", NSHTTPCookiePath : @"/"}];
  AVURLAsset *a = [AVURLAsset URLAssetWithURL:remote(@"ranges/film.mp4")
                                      options:@{@"AVURLAssetHTTPHeaderFieldsKey" : @{@"X-Token" : @"secret"}, AVURLAssetHTTPUserAgentKey : @"Films/1", AVURLAssetHTTPCookiesKey : @[ cookie ]}];
  AVPlayer *p = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:a]];
  Diary *d = [Diary new];
  [d hear:AVPlayerItemNewAccessLogEntryNotification of:p.currentItem as:@"log"];
  CHECK(!p.currentItem.accessLog);
  [p play];
  WAIT([d count:@"log"]);
  WAIT(CMTimeGetSeconds(p.currentTime) > 0.1);
  NEAR(CMTimeGetSeconds(p.currentItem.duration), 3, 0.05);
  INT(a.metadata.count > 0, 1);
  NSArray *lines = [asked() componentsSeparatedByString:@"\n"];
  INT(lines.count, 2);  // the first megabyte and the last one, of more than five
  SAME(lines.firstObject, @"/ranges/film.mp4 bytes=0-1048575 secret Films/1 a=b");
  CHECK([lines.lastObject hasPrefix:@"/ranges/film.mp4 bytes=5242880-"]);
  AVPlayerItemAccessLogEvent *e = p.currentItem.accessLog.events.firstObject;
  INT(e.numberOfMediaRequests, 2);
  CHECK(e.numberOfBytesTransferred > 1 << 20 && e.numberOfBytesTransferred < 3 << 20);
  SAME(e.URI, remote(@"ranges/film.mp4").absoluteString);
  SAME(e.serverAddress, @"127.0.0.1");
  CHECK(e.durationWatched > 0 && e.playbackStartDate && e.numberOfDroppedVideoFrames < 0);
  [d stop];

  p = [AVPlayer playerWithURL:remote(@"absent.mp4")];
  [d hear:AVPlayerItemNewErrorLogEntryNotification of:p.currentItem as:@"error"];
  WAIT([d count:@"error"]);
  AVPlayerItemErrorLogEvent *wrong = p.currentItem.errorLog.events.firstObject;
  INT(wrong.errorStatusCode, 404);
  SAME(wrong.errorDomain, NSURLErrorDomain);
  [d stop];
}

// ---- The app delivers ----
@interface Deliverer : NSObject <AVAssetResourceLoaderDelegate>
@property (nonatomic) NSData *data;
@property (nonatomic) BOOL noRanges, waits;
@property (nonatomic, readonly) NSMutableArray<NSString *> *asked;
@end
@implementation Deliverer
- (instancetype)init {
  if ((self = [super init])) _asked = [NSMutableArray array];
  return self;
}
- (BOOL)resourceLoader:(AVAssetResourceLoader *)loader shouldWaitForLoadingOfRequestedResource:(AVAssetResourceLoadingRequest *)r {
  AVAssetResourceLoadingDataRequest *d = r.dataRequest;
  NSString *host = r.request.URL.host;
  @synchronized(_asked) {
    [_asked addObject:F(@"%@%lld+%ld%@", r.contentInformationRequest ? @"info " : @"", d.requestedOffset, (long)d.requestedLength, d.requestsAllDataToEndOfResource ? @" all" : @"")];
  }
  if ([host isEqual:@"refused"]) return NO;
  if (_waits) return YES;
  if ([host isEqual:@"moved"]) {
    r.redirect = [NSURLRequest requestWithURL:remote(@"film.mp4")];
    r.response = [[NSHTTPURLResponse alloc] initWithURL:r.request.URL statusCode:302 HTTPVersion:nil headerFields:nil];
    [r finishLoading];
    return YES;
  }
  if ([host isEqual:@"broken"]) {
    [r finishLoadingWithError:[NSError errorWithDomain:@"Films" code:7 userInfo:nil]];
    return YES;
  }
  r.contentInformationRequest.contentType = AVFileTypeMPEG4;
  r.contentInformationRequest.contentLength = _data.length;
  r.contentInformationRequest.byteRangeAccessSupported = !_noRanges;
  NSUInteger end = MIN(_data.length, (NSUInteger)(d.requestedOffset + d.requestedLength));
  dispatch_async(dispatch_get_global_queue(0, 0), ^{  // in small parts, from elsewhere
    while (d.currentOffset < (long long)end) {
      NSUInteger from = (NSUInteger)d.currentOffset;
      [d respondWithData:[self.data subdataWithRange:NSMakeRange(from, MIN(5000, end - from))]];
    }
    [r finishLoading];
  });
  return YES;
}
- (void)resourceLoader:(AVAssetResourceLoader *)loader didCancelLoadingRequest:(AVAssetResourceLoadingRequest *)r {
  @synchronized(_asked) {
    [_asked addObject:r.cancelled ? @"cancelled" : @"cancelled?"];
  }
}
@end
static AVURLAsset *own(NSString *host, Deliverer *d, dispatch_queue_t queue) {
  AVURLAsset *a = [AVURLAsset assetWithURL:[NSURL URLWithString:F(@"films://%@/film.mp4", host)]];
  [a.resourceLoader setDelegate:d queue:queue];
  return a;
}
void check_loader(void) {
  Deliverer *d = [Deliverer new];
  d.data = [NSData dataWithContentsOfURL:clip(@"film.mp4")];
  long all = (long)d.data.length;
  AVPlayer *p = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:own(@"parts", d, dispatch_get_main_queue())]];
  WAIT(p.currentItem.status != AVPlayerItemStatusUnknown);
  INT(p.currentItem.status, AVPlayerItemStatusReadyToPlay);
  SAME(d.asked, (@[ @"info 0+2", F(@"0+%ld", all) ]));

  d.noRanges = YES;
  [d.asked removeAllObjects];
  AVURLAsset *a = own(@"whole", d, dispatch_queue_create("films", NULL));
  NEAR(CMTimeGetSeconds(a.duration), 3, 0.05);  // waits for it, while another queue delivers
  SAME(d.asked, (@[ @"info 0+2", F(@"0+%ld all", all) ]));

  dispatch_queue_t queue = dispatch_queue_create("more films", NULL);
  NEAR(CMTimeGetSeconds(own(@"moved", d, queue).duration), 3, 0.05);
  NSError *error;
  a = own(@"refused", d, queue);
  INT(a.tracks.count, 0);
  [a statusOfValueForKey:@"tracks" error:&error];
  INT(error.code, NSURLErrorUnsupportedURL);
  a = own(@"broken", d, queue);
  INT(a.tracks.count, 0);
  [a statusOfValueForKey:@"tracks" error:&error];
  SAME(error.domain, @"Films");

  d.waits = YES;
  [d.asked removeAllObjects];
  a = own(@"never", d, dispatch_get_main_queue());
  INT(a.tracks.count, 0);  // it cannot wait here for what only this thread delivers
  WAIT(d.asked.count == 1);
  [a cancelLoading];
  WAIT(d.asked.count == 2);
  SAME(d.asked.lastObject, @"cancelled");
  INT([a statusOfValueForKey:@"tracks" error:NULL], AVKeyValueStatusCancelled);
}

void check_radio(void) {
  AVPlayer *p = [AVPlayer playerWithURL:remote(@"radio")];
  [p play];
  WAIT(CMTimeGetSeconds(p.currentTime) > 0.1);
  CHECK(CMTIME_IS_INDEFINITE(p.currentItem.duration));
  INT(p.timeControlStatus, AVPlayerTimeControlStatusPlaying);
}

// ---- Words ----
void check_metadata(void) {
  NSArray *common = [AVAsset assetWithURL:clip(@"film.mp4")].commonMetadata;
  AVMetadataItem *title = [AVMetadataItem metadataItemsFromArray:common filteredByIdentifier:AVMetadataCommonIdentifierTitle].firstObject;
  CHECK(title.stringValue.length > 0);
  SAME(title.commonKey, AVMetadataCommonKeyTitle);
  SAME(title.identifier, AVMetadataIdentifieriTunesMetadataSongName);
  SAME(title.keySpace, AVMetadataKeySpaceiTunes);
  SAME((id)title.key, @"©nam");
  CHECK([AVMetadataItem metadataItemsFromArray:common withKey:AVMetadataCommonKeyArtist keySpace:AVMetadataKeySpaceCommon].count == 1);
  AVAsset *mp3 = [AVAsset assetWithURL:clip(@"sound.mp3")];
  CHECK([mp3.availableMetadataFormats containsObject:AVMetadataFormatID3Metadata]);
  title = [AVMetadataItem metadataItemsFromArray:[mp3 metadataForFormat:AVMetadataFormatID3Metadata] filteredByIdentifier:AVMetadataIdentifierID3MetadataTitleDescription].firstObject;
  CHECK(title.stringValue.length > 0);
  AVMutableMetadataItem *m = [AVMutableMetadataItem metadataItem];
  m.identifier = AVMetadataIdentifieriTunesMetadataArtist;
  m.value = @"12.5";
  SAME(m.keySpace, AVMetadataKeySpaceiTunes);
  SAME(m.commonKey, AVMetadataCommonKeyArtist);
  SAME(m.numberValue, @12.5);
  AVMetadataItem *copy = [m copy];
  m.value = @"2026-01-31";
  SAME(copy.stringValue, @"12.5");
  NEAR(m.dateValue.timeIntervalSince1970, 1769817600, 1);
  m.key = @"covr";
  SAME(m.identifier, AVMetadataIdentifieriTunesMetadataCoverArt);
  SAME([AVMetadataItem identifierForKey:@"com.apple.quicktime.make" keySpace:AVMetadataKeySpaceQuickTimeMetadata], AVMetadataIdentifierQuickTimeMetadataMake);
}
void check_selection(void) {
  AVAsset *a = [AVAsset assetWithURL:clip(@"languages.mp4")];
  AVMediaSelectionGroup *g = [a mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicAudible];
  INT(g.options.count, 2);
  SAME(a.availableMediaCharacteristicsWithMediaSelectionOptions, @[ AVMediaCharacteristicAudible ]);
  SAME(g.defaultOption, g.options[0]);
  SAME([g.options[1] displayNameWithLocale:[NSLocale localeWithLocaleIdentifier:@"en_US"]], @"German");
  AVPlayerItem *i = [AVPlayerItem playerItemWithAsset:a];
  SAME([i.currentMediaSelection selectedMediaOptionInMediaSelectionGroup:g], g.options[0]);
  NSArray *german = [AVMediaSelectionGroup mediaSelectionOptionsFromArray:g.options withLocale:[NSLocale localeWithLocaleIdentifier:@"de_DE"]];
  SAME(german, @[ g.options[1] ]);
  [i selectMediaOption:german.firstObject inMediaSelectionGroup:g];
  SAME([i.currentMediaSelection selectedMediaOptionInMediaSelectionGroup:g], g.options[1]);
  AVMutableMetadataItem *shown = [AVMutableMetadataItem metadataItem];
  shown.identifier = AVMetadataCommonIdentifierTitle;
  shown.value = @"A title";
  i.externalMetadata = @[ shown ];  // a gap
  SAME(((AVPlayerItem *)[i copy]).externalMetadata.firstObject.stringValue, @"A title");
  [i selectMediaOption:nil inMediaSelectionGroup:g];  // this group is never without one
  SAME([i.currentMediaSelection selectedMediaOptionInMediaSelectionGroup:g], g.options[1]);
  CHECK(![[AVAsset assetWithURL:clip(@"film.mp4")] mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicAudible]);
}
