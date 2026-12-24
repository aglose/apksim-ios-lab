// NSFileCoordinator among the coordinators and presenters of this process.
#import <Foundation/Foundation.h>

@interface NSFileAccessIntent () {
 @package
  BOOL _writes;
  NSUInteger _options;
}
@end
@implementation NSFileAccessIntent
static NSFileAccessIntent *intent(NSURL *url, BOOL writes, NSUInteger options) {
  if (!url) [NSException raise:NSInvalidArgumentException format:@"NSFileCoordinator: nil URL"];
  NSFileAccessIntent *i = [[NSFileAccessIntent alloc] init];
  i->_URL = [url copy];
  i->_writes = writes;
  i->_options = options;
  return i;
}
+ (instancetype)readingIntentWithURL:(NSURL *)url options:(NSFileCoordinatorReadingOptions)options { return intent(url, NO, options); }
+ (instancetype)writingIntentWithURL:(NSURL *)url options:(NSFileCoordinatorWritingOptions)options { return intent(url, YES, options); }
@end

// One access that goes on.
@interface APXFileAccess : NSObject {
 @package
  NSArray<NSFileAccessIntent *> *_intents;
  NSString *_purpose;
  NSThread *_thread;
}
@end
@implementation APXFileAccess
@end

static NSCondition *turn;  // guards both
static NSMutableArray<APXFileAccess *> *active;
static NSMutableArray<id<NSFilePresenter>> *presenters;

// 0: neither is in the other, 1: the same item, 2: `url` is inside `folder`.
static int within(NSURL *url, NSURL *folder) {
  NSString *a = url.URLByStandardizingPath.path, *b = folder.URLByStandardizingPath.path;
  if (!a || !b) return 0;
  return [a isEqual:b] ? 1 : [a hasPrefix:[b hasSuffix:@"/"] ? b : [b stringByAppendingString:@"/"]] ? 2 : 0;
}
static BOOL collide(NSArray<NSFileAccessIntent *> *a, NSArray<NSFileAccessIntent *> *b) {
  for (NSFileAccessIntent *x in a)
    for (NSFileAccessIntent *y in b) if ((x->_writes || y->_writes) && (within(x.URL, y.URL) || within(y.URL, x.URL))) return YES;
  return NO;
}

@implementation NSFileCoordinator {
  id<NSFilePresenter> _presenter;
  BOOL _cancelled;
}
+ (void)initialize {
  if (self != [NSFileCoordinator class]) return;
  turn = [[NSCondition alloc] init];
  active = [NSMutableArray array];
  presenters = [NSMutableArray array];
}
+ (void)addFilePresenter:(id<NSFilePresenter>)p {
  [turn lock];
  if ([presenters indexOfObjectIdenticalTo:p] == NSNotFound) [presenters addObject:p];
  [turn unlock];
}
+ (void)removeFilePresenter:(id<NSFilePresenter>)p {
  [turn lock];
  [presenters removeObjectIdenticalTo:p];
  [turn unlock];
}
+ (NSArray *)filePresenters {
  [turn lock];
  NSArray *all = [presenters copy];
  [turn unlock];
  return all;
}
- (instancetype)init { return [self initWithFilePresenter:nil]; }
- (instancetype)initWithFilePresenter:(id<NSFilePresenter>)p {
  if ((self = [super init])) {
    _presenter = p;
    _purposeIdentifier = [NSUUID UUID].UUIDString;
  }
  return self;
}
- (void)cancel {
  [turn lock];
  _cancelled = YES;
  [turn broadcast];
  [turn unlock];
}

// Runs `ask` on a presenter's queue and waits until the block that it hands on has been called.
static void ask(id<NSFilePresenter> p, void (^what)(dispatch_block_t done)) {
  NSOperationQueue *queue = p.presentedItemOperationQueue;
  dispatch_semaphore_t told = dispatch_semaphore_create(0);
  dispatch_block_t done = ^{ dispatch_semaphore_signal(told); };
  if (!queue || queue == NSOperationQueue.currentQueue) what(done);  // to wait for this queue's next turn would be forever
  else [queue addOperationWithBlock:^{ what(done); }];
  dispatch_semaphore_wait(told, DISPATCH_TIME_FOREVER);
}
- (NSArray<id<NSFilePresenter>> *)_apxOthersOf:(NSURL *)url {
  NSMutableArray *some = [NSMutableArray array];
  for (id<NSFilePresenter> p in [NSFileCoordinator filePresenters]) if (p != _presenter && p.presentedItemURL && within(url, p.presentedItemURL)) [some addObject:p];
  return some;
}
// Lets the presenters save and step back; what they want called afterwards goes into `after`.
- (NSError *)_apxAsk:(NSFileAccessIntent *)i after:(NSMutableArray *)after {
  __block NSError *failed = nil;
  for (id<NSFilePresenter> p in [self _apxOthersOf:i.URL]) {
    BOOL same = within(i.URL, p.presentedItemURL) == 1, deletes = i->_writes && i->_options & NSFileCoordinatorWritingForDeleting;
    void (^back)(dispatch_block_t, dispatch_block_t) = ^(dispatch_block_t again, dispatch_block_t done) {
      if (again) @synchronized(after) { [after addObject:^{ ask(p, ^(dispatch_block_t end) { again(); end(); }); }]; }
      done();
    };
    if (i->_writes && [p respondsToSelector:@selector(relinquishPresentedItemToWriter:)])
      ask(p, ^(dispatch_block_t done) { [p relinquishPresentedItemToWriter:^(dispatch_block_t again) { back(again, done); }]; });
    if (!i->_writes && [p respondsToSelector:@selector(relinquishPresentedItemToReader:)])
      ask(p, ^(dispatch_block_t done) { [p relinquishPresentedItemToReader:^(dispatch_block_t again) { back(again, done); }]; });
    BOOL saves = i->_writes ? (i->_options & (NSFileCoordinatorWritingForMerging | NSFileCoordinatorWritingForMoving)) != 0 : !(i->_options & NSFileCoordinatorReadingWithoutChanges);
    if (saves && !failed && [p respondsToSelector:@selector(savePresentedItemChangesWithCompletionHandler:)])
      ask(p, ^(dispatch_block_t done) { [p savePresentedItemChangesWithCompletionHandler:^(NSError *e) { failed = e; done(); }]; });
    if (deletes && !failed && same && [p respondsToSelector:@selector(accommodatePresentedItemDeletionWithCompletionHandler:)])
      ask(p, ^(dispatch_block_t done) { [p accommodatePresentedItemDeletionWithCompletionHandler:^(NSError *e) { failed = e; done(); }]; });
    if (deletes && !failed && !same && [p respondsToSelector:@selector(accommodatePresentedSubitemDeletionAtURL:completionHandler:)])
      ask(p, ^(dispatch_block_t done) { [p accommodatePresentedSubitemDeletionAtURL:i.URL completionHandler:^(NSError *e) { failed = e; done(); }]; });
  }
  return failed;
}
- (void)_apxAccess:(NSArray<NSFileAccessIntent *> *)intents by:(void(NS_NOESCAPE ^)(NSError *))accessor {
  APXFileAccess *a = [[APXFileAccess alloc] init];
  a->_intents = intents;
  a->_purpose = self.purposeIdentifier;
  a->_thread = NSThread.currentThread;
  [turn lock];
  for (;;) {
    BOOL wait = NO;
    for (APXFileAccess *o in active)
      if (![o->_purpose isEqual:a->_purpose] && o->_thread != a->_thread && collide(o->_intents, intents)) wait = YES;
    if (!wait || _cancelled) break;
    [turn wait];
  }
  BOOL cancelled = _cancelled;
  if (!cancelled) [active addObject:a];
  [turn unlock];
  if (cancelled) {
    accessor([NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil]);
    return;
  }
  NSMutableArray *after = [NSMutableArray array];
  NSError *error = nil;
  for (NSFileAccessIntent *i in intents) error = error ?: [self _apxAsk:i after:after];
  @try {
    accessor(error);
  } @finally {
    for (dispatch_block_t again in after) again();
    [turn lock];
    [active removeObjectIdenticalTo:a];
    [turn broadcast];
    [turn unlock];
  }
  if (error) return;
  for (NSFileAccessIntent *i in intents) {
    if (!i->_writes || i->_options & (NSFileCoordinatorWritingForDeleting | NSFileCoordinatorWritingForMoving)) continue;
    for (id<NSFilePresenter> p in [self _apxOthersOf:i.URL])
      [p.presentedItemOperationQueue addOperationWithBlock:^{
        if (within(i.URL, p.presentedItemURL) == 1) { if ([p respondsToSelector:@selector(presentedItemDidChange)]) [p presentedItemDidChange]; }
        else if ([p respondsToSelector:@selector(presentedSubitemDidChangeAtURL:)]) [p presentedSubitemDidChangeAtURL:i.URL];
        else if ([p respondsToSelector:@selector(presentedItemDidChange)]) [p presentedItemDidChange];
      }];
  }
}
- (void)_apxAccess:(NSArray *)intents error:(NSError **)error then:(void(NS_NOESCAPE ^)(void))accessor {
  __block NSError *failed = nil;
  [self _apxAccess:intents by:^(NSError *e) {
    failed = e;
    if (!e) accessor();
  }];
  if (error) *error = failed;
}

static NSURL *opened(NSURL *url, NSFileCoordinatorReadingOptions options) {
  return options & NSFileCoordinatorReadingResolvesSymbolicLink ? url.URLByResolvingSymlinksInPath : url;
}
- (void)coordinateReadingItemAtURL:(NSURL *)url options:(NSFileCoordinatorReadingOptions)options error:(NSError **)error byAccessor:(void(NS_NOESCAPE ^)(NSURL *))reader {
  [self _apxAccess:@[ intent(url, NO, options) ] error:error then:^{ reader(opened(url, options)); }];
}
- (void)coordinateWritingItemAtURL:(NSURL *)url options:(NSFileCoordinatorWritingOptions)options error:(NSError **)error byAccessor:(void(NS_NOESCAPE ^)(NSURL *))writer {
  [self _apxAccess:@[ intent(url, YES, options) ] error:error then:^{ writer(url); }];
}
- (void)coordinateReadingItemAtURL:(NSURL *)from options:(NSFileCoordinatorReadingOptions)reading writingItemAtURL:(NSURL *)to
                           options:(NSFileCoordinatorWritingOptions)writing error:(NSError **)error byAccessor:(void(NS_NOESCAPE ^)(NSURL *, NSURL *))both {
  [self _apxAccess:@[ intent(from, NO, reading), intent(to, YES, writing) ] error:error then:^{ both(opened(from, reading), to); }];
}
- (void)coordinateWritingItemAtURL:(NSURL *)one options:(NSFileCoordinatorWritingOptions)options writingItemAtURL:(NSURL *)two
                           options:(NSFileCoordinatorWritingOptions)others error:(NSError **)error byAccessor:(void(NS_NOESCAPE ^)(NSURL *, NSURL *))both {
  [self _apxAccess:@[ intent(one, YES, options), intent(two, YES, others) ] error:error then:^{ both(one, two); }];
}
- (void)prepareForReadingItemsAtURLs:(NSArray<NSURL *> *)from options:(NSFileCoordinatorReadingOptions)reading writingItemsAtURLs:(NSArray<NSURL *> *)to
                             options:(NSFileCoordinatorWritingOptions)writing error:(NSError **)error byAccessor:(void(NS_NOESCAPE ^)(void (^)(void)))batch {
  if (error) *error = nil;
  dispatch_semaphore_t ended = dispatch_semaphore_create(0);
  batch(^{ dispatch_semaphore_signal(ended); });
  dispatch_semaphore_wait(ended, DISPATCH_TIME_FOREVER);
}
- (void)coordinateAccessWithIntents:(NSArray<NSFileAccessIntent *> *)intents queue:(NSOperationQueue *)queue byAccessor:(void (^)(NSError *))accessor {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    [self _apxAccess:intents by:^(NSError *error) {
      NSOperation *op = [NSBlockOperation blockOperationWithBlock:^{ accessor(error); }];
      [queue addOperation:op];
      [op waitUntilFinished];
    }];
  });
}
- (void)itemAtURL:(NSURL *)from willMoveToURL:(NSURL *)to {}
- (void)itemAtURL:(NSURL *)from didMoveToURL:(NSURL *)to {
  for (id<NSFilePresenter> p in [self _apxOthersOf:from])
    [p.presentedItemOperationQueue addOperationWithBlock:^{
      if (within(from, p.presentedItemURL) == 1) { if ([p respondsToSelector:@selector(presentedItemDidMoveToURL:)]) [p presentedItemDidMoveToURL:to]; }
      else if ([p respondsToSelector:@selector(presentedSubitemAtURL:didMoveToURL:)]) [p presentedSubitemAtURL:from didMoveToURL:to];
    }];
}
@end
