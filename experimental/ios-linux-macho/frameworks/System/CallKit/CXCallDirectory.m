// Call directory extensions: numbers with labels and numbers to block. The user has to enable one (`call directory
// enable`). On a phone an extension is a process of its own; here its code is loaded into the app.
#import "CallKit_Private.h"
#include <dlfcn.h>

// UNDOCUMENTED: how many entries one extension may have.
enum { kMostEntries = 1000000 };

// What is kept: {IDENTIFIER: {enabled: BOOL, loaded: BOOL, labels: {NUMBER: LABEL}, blocked: [NUMBER]}}
static NSMutableDictionary<NSString *, NSMutableDictionary *> *gExtensions;
static NSMutableSet<NSString *> *gLoading;
static id of_kind(Class kind, id value) { return [value isKindOfClass:kind] ? value : nil; }
static NSMutableDictionary *state(NSString *identifier) {  // under the lock
  if (!gExtensions) {
    gExtensions = [NSMutableDictionary dictionary];
    gLoading = [NSMutableSet set];
    NSDictionary *kept = of_kind([NSDictionary class], ApxStoreRead(@"calldirectory.plist"));
    for (NSString *k in kept) if ([kept[k] isKindOfClass:[NSDictionary class]]) gExtensions[k] = [kept[k] mutableCopy];
  }
  if (!identifier) return nil;
  if (!gExtensions[identifier]) gExtensions[identifier] = [NSMutableDictionary dictionary];
  return gExtensions[identifier];
}
NSString *ApxDirectoryLabel(NSString *number) {
  ApxCallsLock();
  state(nil);
  NSString *label = nil;
  for (NSDictionary *e in gExtensions.allValues)
    if (!label && [e[@"enabled"] boolValue]) label = of_kind([NSDictionary class], e[@"labels"])[number];
  ApxCallsUnlock();
  return label;
}
BOOL ApxDirectoryBlocks(NSString *number) {
  ApxCallsLock();
  state(nil);
  BOOL blocks = NO;
  for (NSDictionary *e in gExtensions.allValues)
    blocks |= [e[@"enabled"] boolValue] && [of_kind([NSArray class], e[@"blocked"]) containsObject:number];
  ApxCallsUnlock();
  return blocks;
}
static NSArray<NSBundle *> *installed(void) {
  NSMutableArray *found = [NSMutableArray array];
  NSString *folder = [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"PlugIns"];
  for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]) {
    if (![name.pathExtension isEqualToString:@"appex"]) continue;
    NSBundle *b = [NSBundle bundleWithPath:[folder stringByAppendingPathComponent:name]];
    NSDictionary *info = of_kind([NSDictionary class], b.infoDictionary[@"NSExtension"]);
    if ([info[@"NSExtensionPointIdentifier"] isEqual:@"com.apple.callkit.call-directory"] && b.bundleIdentifier) [found addObject:b];
  }
  return found;
}
static NSBundle *extension(NSString *identifier) {
  for (NSBundle *b in installed()) if ([b.bundleIdentifier isEqualToString:identifier]) return b;
  return nil;
}
static NSError *failure(NSInteger code) { return [NSError errorWithDomain:CXErrorDomainCallDirectoryManager code:code userInfo:nil]; }

@interface CXCallDirectoryExtensionContext () {
 @package
  void (^_finished)(NSError *error);
}
- (instancetype)initApxIncremental:(BOOL)incremental state:(NSDictionary *)before;
@end
@implementation CXCallDirectoryExtensionContext {
  BOOL _incremental;
  NSInteger _error;  // the first thing that was wrong, or -1
  CXCallDirectoryPhoneNumber _lastLabel, _lastBlock;
 @package
  NSMutableDictionary<NSString *, NSString *> *_labels;
  NSMutableOrderedSet<NSString *> *_blocked;
}
- (instancetype)initApxIncremental:(BOOL)incremental state:(NSDictionary *)before {
  if ((self = [super init])) {
    _incremental = incremental;
    _error = -1;
    _lastLabel = _lastBlock = INT64_MIN;
    _labels = incremental ? [of_kind([NSDictionary class], before[@"labels"]) mutableCopy] : nil;
    NSArray *blocked = incremental ? of_kind([NSArray class], before[@"blocked"]) : nil;
    _blocked = [NSMutableOrderedSet orderedSetWithArray:blocked ?: @[]];
    if (!_labels) _labels = [NSMutableDictionary dictionary];
  }
  return self;
}
- (BOOL)isIncremental { return _incremental; }
- (void)_apxWrong:(NSInteger)code {
  if (_error < 0) _error = code;
}
- (BOOL)_apxNext:(CXCallDirectoryPhoneNumber)number after:(CXCallDirectoryPhoneNumber *)last {
  if (_error >= 0) return NO;
  if (number == *last) [self _apxWrong:CXErrorCodeCallDirectoryManagerErrorDuplicateEntries];
  else if (number < *last) [self _apxWrong:CXErrorCodeCallDirectoryManagerErrorEntriesOutOfOrder];
  else if (_labels.count + _blocked.count >= kMostEntries) [self _apxWrong:CXErrorCodeCallDirectoryManagerErrorMaximumEntriesExceeded];
  *last = number;
  return _error < 0;
}
- (void)addIdentificationEntryWithNextSequentialPhoneNumber:(CXCallDirectoryPhoneNumber)number label:(NSString *)label {
  if ([self _apxNext:number after:&_lastLabel]) _labels[@(number).stringValue] = [label copy] ?: @"";
}
- (void)addBlockingEntryWithNextSequentialPhoneNumber:(CXCallDirectoryPhoneNumber)number {
  if ([self _apxNext:number after:&_lastBlock]) [_blocked addObject:@(number).stringValue];
}
- (BOOL)_apxMayRemove {
  if (!_incremental) [self _apxWrong:CXErrorCodeCallDirectoryManagerErrorUnexpectedIncrementalRemoval];
  return _incremental;
}
- (void)removeAllBlockingEntries { if ([self _apxMayRemove]) [_blocked removeAllObjects]; }
- (void)removeAllIdentificationEntries { if ([self _apxMayRemove]) [_labels removeAllObjects]; }
- (void)removeBlockingEntryWithPhoneNumber:(CXCallDirectoryPhoneNumber)number {
  if ([self _apxMayRemove]) [_blocked removeObject:@(number).stringValue];
}
- (void)removeIdentificationEntryWithPhoneNumber:(CXCallDirectoryPhoneNumber)number {
  if ([self _apxMayRemove]) [_labels removeObjectForKey:@(number).stringValue];
}
- (void)_apxFinish:(NSError *)error {
  void (^finished)(NSError *) = _finished;
  _finished = nil;
  if (!finished) return;
  id<CXCallDirectoryExtensionContextDelegate> d = _delegate;
  if (error && [d respondsToSelector:@selector(requestFailedForExtensionContext:withError:)])
    [d requestFailedForExtensionContext:self withError:error];
  finished(error);
}
- (void)completeRequestWithCompletionHandler:(void (^)(BOOL))completion {
  [self _apxFinish:_error >= 0 ? failure(_error) : nil];
  if (completion) completion(NO);
}
- (void)completeRequestReturningItems:(NSArray *)items completionHandler:(void (^)(BOOL))completion {
  [self completeRequestWithCompletionHandler:completion];
}
- (void)cancelRequestWithError:(NSError *)error {
  [self _apxFinish:error ?: failure(CXErrorCodeCallDirectoryManagerErrorLoadingInterrupted)];
}
@end
@implementation CXCallDirectoryProvider
- (void)beginRequestWithExtensionContext:(CXCallDirectoryExtensionContext *)context {}
@end

static void reload(NSString *identifier, void (^done)(NSError *error)) {
  NSBundle *b = extension(identifier);
  ApxCallsLock();
  NSMutableDictionary *s = b ? state(identifier) : nil;
  NSInteger code = !b                                    ? CXErrorCodeCallDirectoryManagerErrorNoExtensionFound
                   : ![s[@"enabled"] boolValue]          ? CXErrorCodeCallDirectoryManagerErrorExtensionDisabled
                   : [gLoading containsObject:identifier] ? CXErrorCodeCallDirectoryManagerErrorCurrentlyLoading
                                                          : -1;
  if (code < 0) [gLoading addObject:identifier];
  CXCallDirectoryExtensionContext *context = [[CXCallDirectoryExtensionContext alloc] initApxIncremental:[s[@"loaded"] boolValue] state:s];
  ApxCallsUnlock();
  if (code >= 0) {
    done(failure(code));
    return;
  }
  __weak CXCallDirectoryExtensionContext *weak = context;
  __block CXCallDirectoryProvider *provider = nil;  // lives until its request is over
  context->_finished = ^(NSError *error) {
    CXCallDirectoryExtensionContext *c = weak;
    ApxCallsLock();
    [gLoading removeObject:identifier];
    if (!error && c) {
      s[@"loaded"] = @YES;
      s[@"labels"] = [c->_labels copy];
      s[@"blocked"] = c->_blocked.array;
      ApxStoreWrite(@"calldirectory.plist", gExtensions);
    }
    ApxCallsUnlock();
    provider = nil;
    done(error);
  };
  NSString *program = b.infoDictionary[@"CFBundleExecutable"], *kind = b.infoDictionary[@"NSExtension"][@"NSExtensionPrincipalClass"];
  if ([program isKindOfClass:[NSString class]] &&
      !dlopen([b.bundlePath stringByAppendingPathComponent:program].fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL))
    apx_gap([NSString stringWithFormat:@"call directory extension: %s", dlerror() ?: "not loaded"].UTF8String);
  Class principal = [kind isKindOfClass:[NSString class]] ? NSClassFromString(kind) : Nil;
  if (![principal isSubclassOfClass:[CXCallDirectoryProvider class]]) {
    [context cancelRequestWithError:nil];
    return;
  }
  provider = [principal new];
  [provider beginRequestWithExtensionContext:context];
}
@implementation CXCallDirectoryManager
+ (CXCallDirectoryManager *)sharedInstance {
  static CXCallDirectoryManager *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [CXCallDirectoryManager new]; });
  return shared;
}
- (void)getEnabledStatusForExtensionWithIdentifier:(NSString *)identifier
                                 completionHandler:(void (^)(CXCallDirectoryEnabledStatus, NSError *))completion {
  if (!extension(identifier)) {
    ApxOnMain(^{ completion(CXCallDirectoryEnabledStatusUnknown, failure(CXErrorCodeCallDirectoryManagerErrorNoExtensionFound)); });
    return;
  }
  ApxCallsLock();
  BOOL enabled = [state(identifier)[@"enabled"] boolValue];
  ApxCallsUnlock();
  ApxOnMain(^{ completion(enabled ? CXCallDirectoryEnabledStatusEnabled : CXCallDirectoryEnabledStatusDisabled, nil); });
}
- (void)reloadExtensionWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion {
  ApxOnMain(^{ reload(identifier, ^(NSError *error) { if (completion) completion(error); }); });
}
- (void)openSettingsWithCompletionHandler:(void (^)(NSError *))completion {
  apx_gap("CXCallDirectoryManager: there is no Settings app; use: call directory enable");
  if (completion) ApxOnMain(^{ completion(nil); });
}
@end

char *ApxDirectoryCommand(NSArray<NSString *> *words) {
  NSString *verb = words.firstObject ?: @"list", *which = words.count > 1 ? words[1] : installed().firstObject.bundleIdentifier;
  if ([verb isEqual:@"list"]) {
    NSMutableArray *all = [NSMutableArray array];
    ApxCallsLock();
    for (NSBundle *b in installed()) {
      NSDictionary *s = state(b.bundleIdentifier);
      [all addObject:[NSString stringWithFormat:@"%@ %@ labels=%lu blocked=%lu", b.bundleIdentifier,
                                                [s[@"enabled"] boolValue] ? @"enabled" : @"disabled",
                                                (unsigned long)[s[@"labels"] count], (unsigned long)[s[@"blocked"] count]]];
    }
    ApxCallsUnlock();
    return strdup(all.count ? [all componentsJoinedByString:@"; "].UTF8String : "the app has no call directory extension");
  }
  if (![@[ @"enable", @"disable" ] containsObject:verb]) return strdup("error: call directory list|enable [ID]|disable [ID]");
  if (!which || !extension(which)) return strdup("error: the app has no such call directory extension");
  BOOL enable = [verb isEqual:@"enable"];
  ApxCallsLock();
  state(which)[@"enabled"] = @(enable);
  ApxStoreWrite(@"calldirectory.plist", gExtensions);
  ApxCallsUnlock();
  if (enable) reload(which, ^(NSError *e) { if (e) apx_log([@"call directory: " stringByAppendingString:e.description].UTF8String); });  // as a phone does at once
  return strdup("ok");
}
