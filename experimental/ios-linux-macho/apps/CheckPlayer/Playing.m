// Time in one player: the order of what happens, seeks, observers and ends. Never how long something took: only that it did not take less.
#import "Clips.h"

void check_order(void) {
  AVPlayerItem *i = item(@"short.mp4");
  AVPlayer *p = [AVPlayer playerWithPlayerItem:i];
  Diary *d = [Diary new];
  [d watch:i keys:@[ @"status", @"duration", @"presentationSize", @"playbackLikelyToKeepUp" ]];
  [d watch:p keys:@[ @"rate", @"timeControlStatus", @"status" ]];
  [d hear:AVPlayerItemDidPlayToEndTimeNotification of:i as:@"end"];
  [d hear:AVPlayerRateDidChangeNotification of:p as:@"changed"];
  INT(i.status, AVPlayerItemStatusUnknown);
  INT(p.status, AVPlayerStatusUnknown);
  CHECK(CMTIME_IS_INDEFINITE(i.duration) && CMTimeCompare(p.currentTime, kCMTimeZero) == 0);
  [p play];
  INT(p.timeControlStatus, AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate);
  SAME(p.reasonForWaitingToPlay, AVPlayerWaitingWhileEvaluatingBufferingRateReason);
  NSDate *began = [NSDate date];
  WAIT([d count:@"end"]);
  CHECK(-began.timeIntervalSinceNow > 0.9);
  SAME(d.lines, (@[ @"rate 1", @"timeControlStatus 1", @"changed", @"status 1", @"duration 1", @"presentationSize 160x90", @"playbackLikelyToKeepUp 1",
                    @"status 1", @"timeControlStatus 2", @"rate 0", @"timeControlStatus 0", @"changed", @"end" ]));
  CHECK(!p.reasonForWaitingToPlay && p.rate == 0);
  INT(CMTimeCompare(p.currentTime, i.duration), 0);
  CHECK(i.canPlayFastForward && i.playbackLikelyToKeepUp && !i.playbackBufferEmpty);
  INT(i.tracks.count, i.asset.tracks.count);
  NEAR(CMTimeGetSeconds(CMTimeRangeGetEnd([i.loadedTimeRanges.firstObject CMTimeRangeValue])), 1, 0.05);

  [d.lines removeAllObjects];  // at its end it does not start again by itself
  [p play];
  WAIT(p.rate == 0);
  SAME(d.lines, (@[ @"rate 1", @"timeControlStatus 2", @"changed", @"rate 0", @"timeControlStatus 0", @"changed" ]));
  [d stop];
}

void check_loop(void) {  // as many apps do it: from the notification back to the beginning
  AVPlayerItem *i = item(@"short.mp4");
  AVPlayer *p = [AVPlayer playerWithPlayerItem:i];
  p.actionAtItemEnd = AVPlayerActionAtItemEndNone;
  __block int ends = 0;
  __weak AVPlayer *weak = p;
  id token = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification object:i queue:NSOperationQueue.mainQueue
                                                         usingBlock:^(NSNotification *n) {
                                                           if (++ends < 3) [weak seekToTime:kCMTimeZero];
                                                         }];
  p.rate = 2;
  WAIT(ends == 3);
  CHECK(p.rate == 2 && p.timeControlStatus == AVPlayerTimeControlStatusPlaying);
  INT(CMTimeCompare(p.currentTime, i.duration), 0);
  NSDate *later = [NSDate dateWithTimeIntervalSinceNow:0.3];
  WAIT(later.timeIntervalSinceNow < 0);
  INT(ends, 3);
  [NSNotificationCenter.defaultCenter removeObserver:token];
  SAME(thrown(^{ p.actionAtItemEnd = AVPlayerActionAtItemEndAdvance; }), NSInvalidArgumentException);
}

void check_seeks(void) {
  AVPlayer *p = [AVPlayer playerWithPlayerItem:item(@"film.mp4")];
  NSMutableArray *done = [NSMutableArray array];
  Diary *d = [Diary new];
  [d hear:AVPlayerItemTimeJumpedNotification of:p.currentItem as:@"jump"];
  [p seekToTime:at(1) completionHandler:^(BOOL f) { [done addObject:F(@"early %d", f)]; }];  // before it is ready
  WAIT(done.count == 1);
  SAME(done, @[ @"early 1" ]);
  INT(p.currentItem.status, AVPlayerItemStatusReadyToPlay);
  INT(CMTimeCompare(p.currentTime, at(1)), 0);
  [done removeAllObjects];
  CMTime odd = CMTimeMake(1001, 600);
  [p seekToTime:at(2) completionHandler:^(BOOL f) { [done addObject:F(@"first %d", f)]; }];
  [p seekToTime:odd toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL f) { [done addObject:F(@"second %d", f)]; }];
  INT(done.count, 0);
  WAIT(done.count == 2);
  SAME(done, (@[ @"first 0", @"second 1" ]));
  CMTime now = p.currentTime;
  CHECK(now.value == odd.value && now.timescale == odd.timescale);
  INT([d count:@"jump"], 3);
  [done removeAllObjects];
  [p seekToTime:at(99) completionHandler:^(BOOL f) { [done addObject:@(f)]; }];
  WAIT(done.count);
  INT(CMTimeCompare(p.currentTime, p.currentItem.duration), 0);
  [p seekToTime:at(1) completionHandler:^(BOOL f) { [done addObject:@(f)]; }];
  [p.currentItem cancelPendingSeeks];
  WAIT(done.count == 2);
  SAME(done, (@[ @YES, @NO ]));
  SAME(thrown(^{ [p seekToTime:kCMTimeInvalid]; }), NSInvalidArgumentException);
  CHECK(![p.currentItem seekToDate:[NSDate date] completionHandler:nil]);
  [d stop];
}

void check_rates(void) {
  AVPlayer *p = [AVPlayer playerWithPlayerItem:item(@"film.mp4")];
  Diary *d = [Diary new];
  [d hear:AVPlayerItemDidPlayToEndTimeNotification of:p.currentItem as:@"end"];
  p.defaultRate = 2;
  [p play];
  CHECK(p.rate == 2);
  WAIT(p.timeControlStatus == AVPlayerTimeControlStatusPlaying);
  double wall = CACurrentMediaTime(), place = CMTimeGetSeconds(p.currentTime);
  WAIT(CMTimeGetSeconds(p.currentTime) > place + 1);
  CHECK(CACurrentMediaTime() - wall > 0.45 && CACurrentMediaTime() - wall < CMTimeGetSeconds(p.currentTime) - place);
  p.currentItem.forwardPlaybackEndTime = at(2);
  WAIT([d count:@"end"]);
  NEAR(CMTimeGetSeconds(p.currentTime), 2, 1e-6);
  CHECK(p.rate == 0);
  p.rate = -2;  // back to the beginning, which is no end
  WAIT(p.rate == 0);
  NEAR(CMTimeGetSeconds(p.currentTime), 0, 1e-6);
  INT([d count:@"end"], 1);
  [d stop];

  SAME(thrown(^{ [p setRate:1 time:kCMTimeInvalid atHostTime:kCMTimeInvalid]; }), NSInvalidArgumentException);
  p.automaticallyWaitsToMinimizeStalling = NO;
  [p setRate:1 time:at(1) atHostTime:CMTimeMakeWithSeconds(CACurrentMediaTime() + 0.2, 1000000)];
  NEAR(CMTimeGetSeconds(p.currentTime), 1, 1e-6);
  WAIT(CMTimeGetSeconds(p.currentTime) > 1.1);
  [p pause];
  __block int ready = -1;
  [p prerollAtRate:1 completionHandler:^(BOOL f) { ready = f; }];
  WAIT(ready >= 0);
  INT(ready, 1);
}

void check_observers(void) {
  AVPlayer *p = [AVPlayer playerWithPlayerItem:item(@"short.mp4")], *other = [AVPlayer new];
  NSMutableArray<NSNumber *> *times = [NSMutableArray array];
  __block int crossed = 0, removed = 0, elsewhere = 0, wrong = 0;
  id a = [p addPeriodicTimeObserverForInterval:CMTimeMake(1, 4) queue:nil usingBlock:^(CMTime t) {
    if (!NSThread.isMainThread) wrong++;
    [times addObject:@(CMTimeGetSeconds(t))];
  }];
  id b = [p addBoundaryTimeObserverForTimes:@[ [NSValue valueWithCMTime:at(0.3)], [NSValue valueWithCMTime:at(0.7)], [NSValue valueWithCMTime:at(5)] ]
                                      queue:nil usingBlock:^{ crossed++; }];
  id c = [p addPeriodicTimeObserverForInterval:CMTimeMake(1, 10) queue:nil usingBlock:^(CMTime t) { removed++; }];
  dispatch_queue_t queue = dispatch_queue_create("times", NULL);
  id e = [p addPeriodicTimeObserverForInterval:CMTimeMake(1, 10) queue:queue usingBlock:^(CMTime t) {
    if (NSThread.isMainThread) wrong++;
    elsewhere++;
  }];
  [p removeTimeObserver:c];
  Diary *d = [Diary new];
  [d hear:AVPlayerItemDidPlayToEndTimeNotification of:p.currentItem as:@"end"];
  [p play];
  WAIT([d count:@"end"] && times.lastObject.doubleValue > 0.99);
  INT(wrong, 0);
  INT(crossed, 2);
  INT(removed, 0);
  CHECK(elsewhere >= 5);
  NEAR(times.firstObject.doubleValue, 0, 0.05);
  double last = -1;  // a quarter may be late, but none is told twice and none is missing
  int quarters = 0;
  for (NSNumber *t in times) {
    CHECK(t.doubleValue >= last);
    if ((int)(t.doubleValue * 4 + 1e-6) > (int)(last * 4 + 1e-6)) quarters++;
    last = t.doubleValue;
  }
  CHECK(quarters >= 3 && times.count <= 8);
  NSUInteger before = times.count;
  [p seekToTime:at(0.5)];
  WAIT(times.count > before);  // a jump is told while it stands
  NEAR(times.lastObject.doubleValue, 0.5, 1e-6);
  INT(crossed, 2);
  SAME(thrown(^{ [other removeTimeObserver:a]; }), NSInvalidArgumentException);
  for (id o in @[ a, b, e ]) [p removeTimeObserver:o];
  before = times.count;
  [p seekToTime:at(0.1)];
  NSDate *later = [NSDate dateWithTimeIntervalSinceNow:0.2];
  WAIT(later.timeIntervalSinceNow < 0);
  INT(times.count, before);
  [d stop];
}

void check_sources(void) {  // sounds, and films from a server
  for (NSURL *url in @[ clip(@"sound.m4a"), clip(@"sound.mp3"), clip(@"sound.flac"), remote(@"film.mp4") ]) {
    AVPlayer *p = [AVPlayer playerWithURL:url];
    AVPlayerItem *i = p.currentItem;
    [p play];
    WAIT(CMTimeGetSeconds(p.currentTime) > 0.1);
    check_result(i.status == AVPlayerItemStatusReadyToPlay && CMTimeGetSeconds(i.duration) > 0.9, __FILE__, __LINE__, F(@"%@ plays: %@", url, i.error));
    CHECK((i.presentationSize.width > 0) == [url.lastPathComponent hasPrefix:@"film"]);
  }
}
