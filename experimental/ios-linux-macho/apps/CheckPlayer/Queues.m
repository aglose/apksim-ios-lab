// Several items: queues and loops. And layers.
#import "Clips.h"

void check_queue(void) {
  AVPlayerItem *a = item(@"short.mp4"), *b = item(@"sound.flac"), *c = item(@"film.mp4"), *bad = item(@"unknown.mp4");
  AVQueuePlayer *q = [AVQueuePlayer queuePlayerWithItems:@[ a, b ]];
  INT(q.actionAtItemEnd, AVPlayerActionAtItemEndAdvance);
  Diary *d = [Diary new];
  [d watch:q keys:@[ @"rate", @"currentItem" ]];
  [d hear:AVPlayerItemDidPlayToEndTimeNotification of:a as:@"a ends"];
  [d hear:AVPlayerItemDidPlayToEndTimeNotification of:b as:@"b ends"];
  [q play];
  WAIT([d count:@"b ends"]);
  SAME(d.lines, (@[ @"rate 1", @"currentItem sound.flac", @"a ends", @"currentItem -", @"b ends" ]));
  CHECK(!q.currentItem && !q.items.count && q.rate == 1);
  INT(q.timeControlStatus, AVPlayerTimeControlStatusWaitingToPlayAtSpecifiedRate);
  SAME(q.reasonForWaitingToPlay, AVPlayerWaitingWithNoItemToPlayReason);
  CHECK([q canInsertItem:c afterItem:nil]);
  [q insertItem:c afterItem:nil];
  CHECK(q.currentItem == c && ![q canInsertItem:c afterItem:nil]);
  SAME(thrown(^{ [q insertItem:c afterItem:nil]; }), NSInvalidArgumentException);
  WAIT(q.timeControlStatus == AVPlayerTimeControlStatusPlaying);  // it goes on by itself
  [q insertItem:a afterItem:c];
  [q insertItem:b afterItem:c];
  SAME(q.items, (@[ c, b, a ]));
  [q advanceToNextItem];
  [q removeItem:a];
  SAME(q.items, @[ b ]);
  AVPlayer *other = [AVPlayer new];
  SAME(thrown(^{ [other replaceCurrentItemWithPlayerItem:b]; }), NSInvalidArgumentException);
  [q removeAllItems];
  CHECK(!q.currentItem);
  [other replaceCurrentItemWithPlayerItem:b];  // it is free now
  CHECK(other.currentItem == b);
  [other replaceCurrentItemWithPlayerItem:bad];
  WAIT(bad.status == AVPlayerItemStatusFailed);
  [d stop];
}

void check_looper(void) {
  AVQueuePlayer *q = [AVQueuePlayer new];
  AVPlayerLooper *l = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item(@"film.mp4") timeRange:CMTimeRangeMake(at(0.5), at(0.5))];
  Diary *d = [Diary new];
  [d watch:l keys:@[ @"status", @"loopCount" ]];
  [q play];
  WAIT(l.loopCount >= 4);  // more often than there are copies
  SAME([d.lines subarrayWithRange:NSMakeRange(0, 5)], (@[ @"status 1", @"loopCount 1", @"loopCount 2", @"loopCount 3", @"loopCount 4" ]));
  CHECK([l.loopingPlayerItems containsObject:q.currentItem] && q.items.count == l.loopingPlayerItems.count);
  double t = CMTimeGetSeconds(q.currentTime);
  CHECK(t >= 0.5 && t <= 1);
  [l disableLooping];
  WAIT(!q.currentItem);
  [d stop];
  l = [AVPlayerLooper playerLooperWithPlayer:q templateItem:item(@"unknown.mp4")];
  WAIT(l.status == AVPlayerLooperStatusFailed);
  INT(l.error.code, AVErrorDecoderNotFound);
}

void check_layer(void) {
  AVPlayer *p = [AVPlayer playerWithPlayerItem:item(@"film.mp4")];
  AVPlayerLayer *l = [AVPlayerLayer playerLayerWithPlayer:p];
  Diary *d = [Diary new];
  [d watch:l keys:@[ @"readyForDisplay" ]];
  l.frame = CGRectMake(0, 0, 320, 320);
  CHECK(!l.readyForDisplay && CGRectIsEmpty(l.videoRect));
  WAIT(l.readyForDisplay);
  CHECK(CGRectEqualToRect(l.videoRect, CGRectMake(0, 70, 320, 180)));
  l.videoGravity = AVLayerVideoGravityResize;
  CHECK(CGRectEqualToRect(l.videoRect, CGRectMake(0, 0, 320, 320)));
  l.videoGravity = AVLayerVideoGravityResizeAspectFill;
  NEAR(l.videoRect.size.width, 320 * 16 / 9.0, 1e-6);
  [p replaceCurrentItemWithPlayerItem:nil];
  CHECK(!l.readyForDisplay);
  SAME(d.lines, (@[ @"readyForDisplay 1", @"readyForDisplay 0" ]));
  [d stop];
}
