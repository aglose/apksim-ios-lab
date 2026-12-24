// NSFileCoordinator with a presenter in the same process, and NSUbiquitousKeyValueStore without an account.
#import "Check.h"

@interface FileWatcher : NSObject <NSFilePresenter>
@property (copy) NSURL *presentedItemURL;
@property (retain) NSOperationQueue *presentedItemOperationQueue;
@property (retain) NSMutableArray<NSString *> *seen;
@end
@implementation FileWatcher
- (void)note:(NSString *)what { @synchronized(self) { [self.seen addObject:what]; } }
- (void)relinquishPresentedItemToWriter:(void (^)(void (^)(void)))writer {
  [self note:@"writer"];
  writer(^{ [self note:@"back"]; });
}
- (void)relinquishPresentedItemToReader:(void (^)(void (^)(void)))reader {
  [self note:@"reader"];
  reader(nil);
}
- (void)savePresentedItemChangesWithCompletionHandler:(void (^)(NSError *))done {
  [self note:@"save"];
  done(nil);
}
- (void)accommodatePresentedItemDeletionWithCompletionHandler:(void (^)(NSError *))done {
  [self note:@"delete"];
  done([NSError errorWithDomain:@"no" code:7 userInfo:nil]);
}
- (void)presentedItemDidChange { [self note:@"changed"]; }
- (void)presentedItemDidMoveToURL:(NSURL *)url { [self note:url.lastPathComponent]; }
- (void)presentedSubitemDidChangeAtURL:(NSURL *)url { [self note:[@"sub " stringByAppendingString:url.lastPathComponent]]; }
@end

void check_coordination(void) {
  NSURL *folder = [NSURL fileURLWithPath:NSTemporaryDirectory()], *file = [folder URLByAppendingPathComponent:@"doc.txt"];
  FileWatcher *w = [[FileWatcher alloc] init];
  w.presentedItemURL = file;
  w.presentedItemOperationQueue = [[NSOperationQueue alloc] init];
  w.presentedItemOperationQueue.maxConcurrentOperationCount = 1;
  w.seen = [NSMutableArray array];
  [NSFileCoordinator addFilePresenter:w];
  INT(NSFileCoordinator.filePresenters.count, 1);
  NSFileCoordinator *c = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
  __block int ran = 0;
  NSError *error = nil;
  [c coordinateWritingItemAtURL:file options:0 error:&error byAccessor:^(NSURL *u) {
    ran++;
    [@"x" writeToURL:u atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  }];
  [w.presentedItemOperationQueue waitUntilAllOperationsAreFinished];
  CHECK(ran == 1 && !error);
  SAME(w.seen, @[ @"writer", @"back", @"changed" ]);
  [w.seen removeAllObjects];
  [c coordinateReadingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) { SAME([NSString stringWithContentsOfURL:u encoding:4 error:NULL], @"x"); }];
  SAME(w.seen, @[ @"reader", @"save" ]);
  [w.seen removeAllObjects];
  // The presenter does not agree to the deletion.
  [c coordinateWritingItemAtURL:file options:NSFileCoordinatorWritingForDeleting error:&error byAccessor:^(NSURL *u) { ran++; }];
  CHECK(ran == 1 && error.code == 7);
  [c itemAtURL:file didMoveToURL:[folder URLByAppendingPathComponent:@"moved"]];
  [w.presentedItemOperationQueue waitUntilAllOperationsAreFinished];
  SAME(w.seen, @[ @"writer", @"delete", @"back", @"moved" ]);
  [w.seen removeAllObjects];
  // Its own coordinator does not tell it, and others tell the presenter of the folder.
  [[[NSFileCoordinator alloc] initWithFilePresenter:w] coordinateWritingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) {}];
  w.presentedItemURL = folder;
  [c coordinateWritingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) {}];
  [w.presentedItemOperationQueue waitUntilAllOperationsAreFinished];
  SAME(w.seen, @[ @"writer", @"back", @"sub doc.txt" ]);
  [NSFileCoordinator removeFilePresenter:w];
  INT(NSFileCoordinator.filePresenters.count, 0);

  // Writers take turns, readers do not.
  __block int inside = 0, most = 0;
  dispatch_group_t all = dispatch_group_create();
  for (int i = 0; i < 6; i++)
    dispatch_group_async(all, dispatch_get_global_queue(0, 0), ^{
      [[[NSFileCoordinator alloc] init] coordinateWritingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) {
        most = MAX(most, ++inside);
        usleep(2000);
        inside--;
      }];
    });
  dispatch_group_wait(all, DISPATCH_TIME_FOREVER);
  INT(most, 1);
  dispatch_semaphore_t together = dispatch_semaphore_create(0);
  dispatch_group_async(all, dispatch_get_global_queue(0, 0), ^{
    [[[NSFileCoordinator alloc] init] coordinateReadingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) { dispatch_semaphore_wait(together, DISPATCH_TIME_FOREVER); }];
  });
  [[[NSFileCoordinator alloc] init] coordinateReadingItemAtURL:file options:0 error:NULL byAccessor:^(NSURL *u) { dispatch_semaphore_signal(together); }];
  dispatch_group_wait(all, DISPATCH_TIME_FOREVER);
  dispatch_semaphore_t told = dispatch_semaphore_create(0);
  __block BOOL fine = NO;
  [c coordinateAccessWithIntents:@[ [NSFileAccessIntent readingIntentWithURL:file options:0], [NSFileAccessIntent writingIntentWithURL:folder options:0] ]
                           queue:w.presentedItemOperationQueue
                      byAccessor:^(NSError *e) {
                        fine = !e && NSOperationQueue.currentQueue == w.presentedItemOperationQueue;
                        dispatch_semaphore_signal(told);
                      }];
  dispatch_semaphore_wait(told, DISPATCH_TIME_FOREVER);
  CHECK(fine);

  NSUbiquitousKeyValueStore *store = NSUbiquitousKeyValueStore.defaultStore;
  [store setLongLong:1LL << 40 forKey:@"n"];
  [store setObject:@[ @"a" ] forKey:@"cloud-list"];
  [store setBool:YES forKey:@"b"];
  CHECK([store synchronize] && [store longLongForKey:@"n"] == 1LL << 40 && [store boolForKey:@"b"] && ![store stringForKey:@"n"]);
  SAME([store arrayForKey:@"cloud-list"], @[ @"a" ]);
  INT(store.dictionaryRepresentation.count, 3);
  CHECK(![NSUserDefaults.standardUserDefaults objectForKey:@"cloud-list"]);
  [store removeObjectForKey:@"cloud-list"];
  CHECK(![store objectForKey:@"cloud-list"]);
}
