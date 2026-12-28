// The domains of an app's file provider, kept in its data, and the folder in which a provider that keeps its files itself has them.
// UNDOCUMENTED: the numbers of the errors, the bytes of the first pages, and how a placeholder is called and written.
#import <FileProvider/FileProvider.h>
#import "ApxSystem_Private.h"

NSFileProviderItemIdentifier const NSFileProviderRootContainerItemIdentifier = @"NSFileProviderRootContainerItemIdentifier";
NSFileProviderItemIdentifier const NSFileProviderWorkingSetContainerItemIdentifier = @"NSFileProviderWorkingSetContainerItemIdentifier";
NSFileProviderItemIdentifier const NSFileProviderTrashContainerItemIdentifier = @"NSFileProviderTrashContainerItemIdentifier";
// They are constant to who uses them, but a data object is not one that a compiler can write down.
NSData *gByName __asm("_NSFileProviderInitialPageSortedByName") __attribute__((used)), *gByDate __asm("_NSFileProviderInitialPageSortedByDate") __attribute__((used));
NSErrorDomain const NSFileProviderErrorDomain = @"NSFileProviderErrorDomain";
NSString *const NSFileProviderErrorCollidingItemKey = @"NSFileProviderErrorCollidingItem";
NSString *const NSFileProviderErrorItemKey = @"NSFileProviderErrorItem";
NSString *const NSFileProviderErrorNonExistentItemIdentifierKey = @"NSFileProviderErrorNonExistentItemIdentifier";
NSNotificationName const NSFileProviderDomainDidChange = @"NSFileProviderDomainDidChange";
__attribute__((constructor)) static void pages(void) {
  @autoreleasepool {
    gByName = [@"apx-name" dataUsingEncoding:NSUTF8StringEncoding];
    gByDate = [@"apx-date" dataUsingEncoding:NSUTF8StringEncoding];
  }
}

static NSError *failure(NSInteger code, NSString *text) {
  return [NSError errorWithDomain:NSFileProviderErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : text}];
}
static void answer(void (^completion)(NSError *), NSError *error) {
  if (completion) dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completion(error); });
}
static void nobody(void) { apx_gap("FileProvider: nothing runs an app's provider, as there is no Files app that would ask it"); }

@implementation NSFileProviderItemVersion
+ (NSData *)beforeFirstSyncComponent { return [@"apx-before-first-sync" dataUsingEncoding:NSUTF8StringEncoding]; }
- (instancetype)initWithContentVersion:(NSData *)content metadataVersion:(NSData *)metadata {
  if ((self = [super init])) _contentVersion = [content copy], _metadataVersion = [metadata copy];
  return self;
}
- (BOOL)isEqual:(NSFileProviderItemVersion *)o {
  return self == o || ([o isKindOfClass:[NSFileProviderItemVersion class]] && [o.contentVersion isEqual:_contentVersion] && [o.metadataVersion isEqual:_metadataVersion]);
}
- (NSUInteger)hash { return _contentVersion.hash; }
@end
@implementation NSFileProviderRequest
@end

@interface NSFileProviderDomain ()
@property (readwrite, getter=isDisconnected) BOOL disconnected;
@end
@implementation NSFileProviderDomain
- (instancetype)initWithIdentifier:(NSString *)identifier displayName:(NSString *)name { return [self _initApx:identifier name:name path:nil]; }
- (instancetype)initWithIdentifier:(NSString *)identifier displayName:(NSString *)name pathRelativeToDocumentStorage:(NSString *)path {
  return [self _initApx:identifier name:name path:path];
}
- (instancetype)_initApx:(NSString *)identifier name:(NSString *)name path:(NSString *)path {
  if ((self = [super init])) {
    _identifier = [identifier copy];
    _displayName = [name copy] ?: @"";
    _pathRelativeToDocumentStorage = [path copy] ?: @"";
    _replicated = !path;  // as documented: such a domain is one of a provider whose files the system keeps
    _userEnabled = YES;
  }
  return self;
}
- (NSDictionary *)_apxPlist {
  NSMutableDictionary *d = [@{@"id" : _identifier, @"name" : _displayName, @"hidden" : @(_hidden), @"off" : @(_disconnected), @"trash" : @(_supportsSyncingTrash),
                              @"search" : @(_supportsStringSearchRequest)} mutableCopy];
  if (!_replicated) d[@"path"] = _pathRelativeToDocumentStorage;
  if (_userInfo && [NSPropertyListSerialization propertyList:_userInfo isValidForFormat:NSPropertyListBinaryFormat_v1_0]) d[@"info"] = _userInfo;
  return d;
}
+ (NSFileProviderDomain *)_apxFromPlist:(NSDictionary *)d {
  if (![d isKindOfClass:[NSDictionary class]] || ![d[@"id"] isKindOfClass:[NSString class]]) return nil;
  NSString *name = d[@"name"], *path = d[@"path"];
  NSFileProviderDomain *o = [[self alloc] _initApx:d[@"id"] name:[name isKindOfClass:[NSString class]] ? name : nil path:[path isKindOfClass:[NSString class]] ? path : nil];
  o.hidden = [d[@"hidden"] boolValue], o.disconnected = [d[@"off"] boolValue], o.supportsSyncingTrash = [d[@"trash"] boolValue];
  o.supportsStringSearchRequest = [d[@"search"] boolValue], o.userInfo = [d[@"info"] isKindOfClass:[NSDictionary class]] ? d[@"info"] : nil;
  return o;
}
- (NSString *)description { return [NSString stringWithFormat:@"<NSFileProviderDomain: %@ (%@)>", _identifier, _displayName]; }
@end

// The list on disk, changed by `change`, which gives NO to leave it as it is.
static BOOL domains(BOOL (^change)(NSMutableDictionary<NSString *, NSFileProviderDomain *> *all)) {
  static NSObject *lock;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSObject new]; });
  @synchronized(lock) {
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    NSArray *kept = ApxStoreRead(@"file-provider");
    if ([kept isKindOfClass:[NSArray class]])
      for (NSDictionary *d in kept) {
        NSFileProviderDomain *one = [NSFileProviderDomain _apxFromPlist:d];
        if (one) all[one.identifier] = one;
      }
    if (!change(all)) return NO;
    NSMutableArray *plists = [NSMutableArray array];
    for (NSString *key in [all.allKeys sortedArrayUsingSelector:@selector(compare:)]) [plists addObject:[all[key] _apxPlist]];
    ApxStoreWrite(@"file-provider", plists.count ? plists : nil);
  }
  ApxOnMain(^{ [NSNotificationCenter.defaultCenter postNotificationName:NSFileProviderDomainDidChange object:nil]; });
  return YES;
}
static NSFileProviderDomain *kept(NSString *identifier) {
  __block NSFileProviderDomain *found;
  domains(^BOOL(NSMutableDictionary *all) {
    found = all[identifier];
    return NO;
  });
  return found;
}
// Whether the app has a file provider among its extensions. Nothing here runs it.
static BOOL provided(void) {
  static BOOL found;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSString *folder = [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"PlugIns"];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]) {
      NSDictionary *info = [NSBundle bundleWithPath:[folder stringByAppendingPathComponent:name]].infoDictionary[@"NSExtension"];
      if ([info isKindOfClass:[NSDictionary class]] && [info[@"NSExtensionPointIdentifier"] isEqual:@"com.apple.fileprovider-nonui"]) found = YES;
    }
  });
  return found;
}
static NSError *unknown(void) { return failure(NSFileProviderErrorProviderDomainNotFound, @"There is no such domain"); }
static NSURL *storage(void) {
  NSURL *library = [[NSFileManager defaultManager] URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
  NSURL *url = [library.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"File Provider Storage" isDirectory:YES];
  [[NSFileManager defaultManager] createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:NULL];
  return url;
}
static NSURL *placeholder(NSURL *url) {
  return [url.URLByDeletingLastPathComponent URLByAppendingPathComponent:[NSString stringWithFormat:@".%@.placeholder", url.lastPathComponent]];
}

@implementation NSFileProviderManager {
  NSFileProviderDomain *_domain;
}
+ (NSFileProviderManager *)defaultManager {
  static NSFileProviderManager *manager;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ manager = [self new]; });
  return manager;
}
+ (instancetype)managerForDomain:(NSFileProviderDomain *)domain {
  if (!domain) return nil;
  NSFileProviderManager *m = [self new];
  m->_domain = domain;
  return m;
}
- (NSString *)providerIdentifier { return [NSBundle mainBundle].bundleIdentifier ?: @""; }
- (NSURL *)documentStorageURL { return storage(); }
+ (NSURL *)placeholderURLForURL:(NSURL *)url { return placeholder(url); }
+ (BOOL)writePlaceholderAtURL:(NSURL *)url withMetadata:(NSFileProviderItem)item error:(NSError **)error {
  NSMutableDictionary *d = [@{@"name" : item.filename ?: @""} mutableCopy];
  if ([item respondsToSelector:@selector(documentSize)]) d[@"size"] = item.documentSize;
  return [[NSPropertyListSerialization dataWithPropertyList:d format:NSPropertyListBinaryFormat_v1_0 options:0 error:error] writeToURL:url options:NSDataWritingAtomic error:error];
}
+ (void)addDomain:(NSFileProviderDomain *)domain completionHandler:(void (^)(NSError *))completion {
  if (!provided()) return answer(completion, failure(NSFileProviderErrorApplicationExtensionNotFound, @"The app has no file provider"));
  if (!domain.identifier) return answer(completion, unknown());
  nobody();
  domains(^BOOL(NSMutableDictionary *all) {
    all[domain.identifier] = domain;
    return YES;
  });
  answer(completion, nil);
}

+ (void)removeDomain:(NSFileProviderDomain *)domain completionHandler:(void (^)(NSError *))completion {
  BOOL ok = domain.identifier && domains(^BOOL(NSMutableDictionary *all) {
    BOOL there = all[domain.identifier] != nil;
    [all removeObjectForKey:domain.identifier];
    return there;
  });
  answer(completion, ok ? nil : unknown());
}
+ (void)removeDomain:(NSFileProviderDomain *)domain mode:(NSFileProviderDomainRemovalMode)mode completionHandler:(void (^)(NSURL *, NSError *))completion {
  [self removeDomain:domain completionHandler:^(NSError *error) { completion(nil, error); }];  // nothing was downloaded, so there is nothing to keep
}
+ (void)removeAllDomainsWithCompletionHandler:(void (^)(NSError *))completion {
  domains(^BOOL(NSMutableDictionary *all) {
    BOOL any = all.count > 0;
    [all removeAllObjects];
    return any;
  });
  answer(completion, nil);
}
+ (void)getDomainsWithCompletionHandler:(void (^)(NSArray<NSFileProviderDomain *> *, NSError *))completion {
  __block NSArray *found;
  domains(^BOOL(NSMutableDictionary *all) {
    found = [all objectsForKeys:[all.allKeys sortedArrayUsingSelector:@selector(compare:)] notFoundMarker:NSNull.null];
    return NO;
  });
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completion(found, nil); });
}
- (void)_apxConnect:(BOOL)on completion:(void (^)(NSError *))completion {
  NSString *identifier = _domain.identifier;
  BOOL ok = identifier && domains(^BOOL(NSMutableDictionary<NSString *, NSFileProviderDomain *> *all) {
    all[identifier].disconnected = !on;
    return all[identifier] != nil;
  });
  if (ok) _domain.disconnected = !on;
  answer(completion, ok ? nil : unknown());
}
- (void)disconnectWithReason:(NSString *)reason options:(NSFileProviderManagerDisconnectionOptions)options completionHandler:(void (^)(NSError *))completion {
  [self _apxConnect:NO completion:completion];
}
- (void)reconnectWithCompletionHandler:(void (^)(NSError *))completion { [self _apxConnect:YES completion:completion]; }
// What the system would pass on to the provider: it is taken, as the app has done its part.
- (void)_apxTold:(void (^)(NSError *))completion {
  nobody();
  answer(completion, !_domain || kept(_domain.identifier) ? nil : unknown());
}
- (void)signalEnumeratorForContainerItemIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion { [self _apxTold:completion]; }
- (void)signalErrorResolved:(NSError *)error completionHandler:(void (^)(NSError *))completion { [self _apxTold:completion]; }
- (void)registerURLSessionTask:(NSURLSessionTask *)task forItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion {
  [self _apxTold:completion];
}
- (void)waitForStabilizationWithCompletionHandler:(void (^)(NSError *))completion { [self _apxTold:completion]; }
- (void)waitForChangesOnItemsBelowItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion { [self _apxTold:completion]; }
// What needs an item: the system has none.
static NSError *noItem(NSString *identifier) {
  nobody();
  return [NSError errorWithDomain:NSFileProviderErrorDomain code:NSFileProviderErrorNoSuchItem
                         userInfo:identifier ? @{NSFileProviderErrorNonExistentItemIdentifierKey : identifier} : nil];
}
- (void)evictItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion { answer(completion, noItem(identifier)); }
- (void)reimportItemsBelowItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion { answer(completion, noItem(identifier)); }
- (void)getUserVisibleURLForItemIdentifier:(NSString *)identifier completionHandler:(void (^)(NSURL *, NSError *))completion {
  answer(^(NSError *error) { completion(nil, error); }, noItem(identifier));
}
+ (void)getIdentifierForUserVisibleFileAtURL:(NSURL *)url completionHandler:(void (^)(NSString *, NSString *, NSError *))completion {
  answer(^(NSError *error) { completion(nil, nil, error); }, noItem(nil));
}
- (NSURL *)_apxFolder:(NSString *)name error:(NSError **)error {
  // The identifier is the app's text: no path is made of it as it is.
  NSString *of = [[_domain.identifier ?: @"default" dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
  of = [of stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
  if (of.length > 200) of = [NSString stringWithFormat:@"%@-%lu", [of substringToIndex:180], (unsigned long)of.hash];
  NSURL *url = [[storage() URLByAppendingPathComponent:name isDirectory:YES] URLByAppendingPathComponent:of isDirectory:YES];
  return [[NSFileManager defaultManager] createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:error] ? url : nil;
}
- (NSURL *)temporaryDirectoryURLWithError:(NSError **)error { return [self _apxFolder:@".tmp" error:error]; }
- (NSURL *)stateDirectoryURLWithError:(NSError **)error { return [self _apxFolder:@".state" error:error]; }
- (NSProgress *)globalProgressForKind:(NSProgressFileOperationKind)kind {
  NSProgress *p = [NSProgress progressWithTotalUnitCount:0];
  p.kind = NSProgressKindFile;
  p.fileOperationKind = kind;
  return p;
}
@end

@implementation NSFileProviderExtension
static NSError *notHere(void) { return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFeatureUnsupportedError userInfo:nil]; }  // for what a subclass did not take over
- (NSFileProviderItem)itemForIdentifier:(NSString *)identifier error:(NSError **)error {
  if (error) *error = [NSError errorWithDomain:NSFileProviderErrorDomain code:NSFileProviderErrorNoSuchItem userInfo:nil];
  return nil;
}
- (NSURL *)URLForItemWithPersistentIdentifier:(NSString *)identifier { return nil; }
- (NSString *)persistentIdentifierForItemAtURL:(NSURL *)url { return nil; }
- (void)providePlaceholderAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))completion { completion(notHere()); }
- (void)startProvidingItemAtURL:(NSURL *)url completionHandler:(void (^)(NSError *))completion { completion(notHere()); }
- (void)stopProvidingItemAtURL:(NSURL *)url {}
- (void)itemChangedAtURL:(NSURL *)url {}
- (id<NSFileProviderEnumerator>)enumeratorForContainerItemIdentifier:(NSString *)identifier error:(NSError **)error {
  if (error) *error = notHere();
  return nil;
}
#define ITEM(first, type, second, type2) \
  -(void)first:(type)a second:(type2)b completionHandler:(void (^)(NSFileProviderItem, NSError *))completion { completion(nil, notHere()); }
ITEM(importDocumentAtURL, NSURL *, toParentItemIdentifier, NSString *)
ITEM(createDirectoryWithName, NSString *, inParentItemIdentifier, NSString *)
ITEM(renameItemWithIdentifier, NSString *, toName, NSString *)
ITEM(untrashItemWithIdentifier, NSString *, toParentItemIdentifier, NSString *)
ITEM(setLastUsedDate, NSDate *, forItemIdentifier, NSString *)
ITEM(setTagData, NSData *, forItemIdentifier, NSString *)
ITEM(setFavoriteRank, NSNumber *, forItemIdentifier, NSString *)
- (void)reparentItemWithIdentifier:(NSString *)identifier toParentItemWithIdentifier:(NSString *)parent newName:(NSString *)name
                 completionHandler:(void (^)(NSFileProviderItem, NSError *))completion { completion(nil, notHere()); }
- (void)trashItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSFileProviderItem, NSError *))completion { completion(nil, notHere()); }
- (void)deleteItemWithIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))completion { completion(notHere()); }
- (NSProgress *)fetchThumbnailsForItemIdentifiers:(NSArray<NSString *> *)identifiers requestedSize:(CGSize)size
                    perThumbnailCompletionHandler:(void (^)(NSString *, NSData *, NSError *))each completionHandler:(void (^)(NSError *))completion {
  completion(notHere());
  return [NSProgress progressWithTotalUnitCount:0];
}
- (NSFileProviderDomain *)domain { return nil; }
- (NSString *)providerIdentifier { return NSFileProviderManager.defaultManager.providerIdentifier; }
- (NSURL *)documentStorageURL { return storage(); }
+ (NSURL *)placeholderURLForURL:(NSURL *)url { return placeholder(url); }
+ (BOOL)writePlaceholderAtURL:(NSURL *)url withMetadata:(NSDictionary<NSURLResourceKey, id> *)metadata error:(NSError **)error {
  NSMutableDictionary *d = [NSMutableDictionary dictionary];
  d[@"name"] = metadata[NSURLNameKey], d[@"size"] = metadata[NSURLFileSizeKey];
  return [[NSPropertyListSerialization dataWithPropertyList:d format:NSPropertyListBinaryFormat_v1_0 options:0 error:error] writeToURL:url options:NSDataWritingAtomic error:error];
}
@end
