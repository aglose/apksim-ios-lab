// Changing the library: requests that are made in a block and carried out together when it returns.
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/message.h>
#import "Photos_Private.h"

enum { kMostAssets = 20000, kMostImage = 128 << 20 };
static const long long kMostVideo = 4LL << 30;
enum { kSetDate = 1, kSetLocation = 2, kSetFavorite = 4, kSetHidden = 8 };
static NSString *const kRequests = @"apksim.photos.requests";  // of the block that this thread runs

static NSError *problem(PHPhotosError code, NSString *why) {
  return [NSError errorWithDomain:PHPhotosErrorDomain code:code userInfo:why ? @{NSLocalizedDescriptionKey : why} : nil];
}
// What the requests of one block work on.
@interface ApxPhotoEdit : NSObject {
 @package
  NSMutableArray<NSDictionary *> *_assets, *_albums;
  NSMutableArray<NSURL *> *_made, *_gone;  // files: away again if the block fails, and away if it does not
}
@end
@implementation ApxPhotoEdit
static NSUInteger placeOf(NSArray<NSDictionary *> *records, NSString *identifier) {
  return [records indexOfObjectPassingTest:^BOOL(NSDictionary *r, NSUInteger i, BOOL *stop) { return [r[@"id"] isEqual:identifier]; }];
}
@end
@interface PHChangeRequest ()
- (NSError *)_apxApply:(ApxPhotoEdit *)edit;
@property (nonatomic, readonly) BOOL _apxAdds;  // which the right to add is enough for
@end
@implementation PHChangeRequest
- (instancetype)init {
  NSMutableArray *requests = NSThread.currentThread.threadDictionary[kRequests];
  if (!requests)
    [NSException raise:NSInternalInconsistencyException
                format:@"This method can only be called from inside of -[PHPhotoLibrary performChanges:completionHandler:] or -[PHPhotoLibrary performChangesAndWait:error:]"];
  if ((self = [super init])) [requests addObject:self];
  return self;
}
- (NSError *)_apxApply:(ApxPhotoEdit *)edit { return nil; }
- (BOOL)_apxAdds { return NO; }
@end

@implementation PHAssetResourceCreationOptions
- (id)copyWithZone:(NSZone *)zone {
  PHAssetResourceCreationOptions *o = [PHAssetResourceCreationOptions new];
  o.originalFilename = _originalFilename;
  o.uniformTypeIdentifier = _uniformTypeIdentifier;
  o.shouldMoveFile = _shouldMoveFile;
  return o;
}
@end
@implementation PHAssetChangeRequest {
 @package
  NSString *_identifier;
  BOOL _creates;
  NSArray<PHAsset *> *_deleted;
  // Where a new one comes from: one of these.
  UIImage *_image;
  NSData *_data;
  NSURL *_url;
  PHAssetMediaType _type;
  PHAssetResourceCreationOptions *_options;
  int _set;  // kSet…
}
+ (instancetype)_apxNew:(PHAssetMediaType)type {
  PHAssetChangeRequest *r = [self new];
  r->_creates = YES;
  r->_type = type;
  r->_identifier = [NSUUID UUID].UUIDString;
  return r;
}
+ (instancetype)creationRequestForAssetFromImage:(UIImage *)image {
  PHAssetChangeRequest *r = [self _apxNew:PHAssetMediaTypeImage];
  r->_image = image;
  return r;
}
+ (instancetype)creationRequestForAssetFromImageAtFileURL:(NSURL *)url {
  if (!url.isFileURL) return nil;
  PHAssetChangeRequest *r = [self _apxNew:PHAssetMediaTypeImage];
  r->_url = url;
  return r;
}
+ (instancetype)creationRequestForAssetFromVideoAtFileURL:(NSURL *)url {
  if (!url.isFileURL) return nil;
  PHAssetChangeRequest *r = [self _apxNew:PHAssetMediaTypeVideo];
  r->_url = url;
  return r;
}
+ (void)deleteAssets:(id<NSFastEnumeration>)assets {
  PHAssetChangeRequest *r = [self new];
  NSMutableArray *all = [NSMutableArray array];
  for (PHAsset *a in assets) [all addObject:a];
  r->_deleted = all;
}
+ (instancetype)changeRequestForAsset:(PHAsset *)asset {
  PHAssetChangeRequest *r = [self new];
  r->_identifier = asset.localIdentifier;
  r->_creationDate = asset.creationDate;
  r->_location = asset.location;
  r->_favorite = asset.favorite;
  r->_hidden = asset.hidden;
  return r;
}
// Only what the app sets is changed: the asset may be another by now than the one that it holds.
- (void)setCreationDate:(NSDate *)date { _creationDate = date, _set |= kSetDate; }
- (void)setLocation:(CLLocation *)location { _location = location, _set |= kSetLocation; }
- (void)setFavorite:(BOOL)favorite { _favorite = favorite, _set |= kSetFavorite; }
- (void)setHidden:(BOOL)hidden { _hidden = hidden, _set |= kSetHidden; }
- (BOOL)_apxAdds { return _creates; }
- (PHObjectPlaceholder *)placeholderForCreatedAsset {
  return _creates ? [[PHObjectPlaceholder alloc] _apxInitWithIdentifier:_identifier] : nil;
}
- (void)_apxDescribe:(NSMutableDictionary *)record {
  if (_set & kSetDate) record[@"created"] = _creationDate ?: record[@"created"];
  if (_set & kSetFavorite) record[@"favorite"] = @(_favorite);
  if (_set & kSetHidden) record[@"hidden"] = @(_hidden);
  if (_set & kSetLocation) {
    record[@"latitude"] = _location ? @(_location.coordinate.latitude) : nil;
    record[@"longitude"] = _location ? @(_location.coordinate.longitude) : nil;
  }
}
// What the file itself says that it is. nil: nothing that the library takes.
static NSDictionary *lookAt(NSURL *url, PHAssetMediaType type) {
  if (type == PHAssetMediaTypeVideo) {
    AVURLAsset *a = [AVURLAsset URLAssetWithURL:url options:nil];
    AVAssetTrack *track = [a tracksWithMediaType:AVMediaTypeVideo].firstObject;
    double seconds = CMTimeGetSeconds(a.duration);
    if (!track) return nil;
    CGRect r = CGRectApplyAffineTransform((CGRect){CGPointZero, track.naturalSize}, track.preferredTransform);
    NSString *uti = [UTType typeWithFilenameExtension:url.pathExtension].identifier;
    return @{@"width" : @(round(fabs(r.size.width))), @"height" : @(round(fabs(r.size.height))),
             @"duration" : @(isfinite(seconds) && seconds > 0 ? seconds : 0), @"uti" : uti ?: @"public.mpeg-4"};
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
  if (!source) return nil;
  NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), NULL));
  NSString *uti = (__bridge NSString *)CGImageSourceGetType(source);
  NSNumber *w = p[(id)kCGImagePropertyPixelWidth], *h = p[(id)kCGImagePropertyPixelHeight];
  BOOL turned = [p[(id)kCGImagePropertyOrientation] integerValue] > 4;
  NSDictionary *found = uti && w.integerValue > 0 && h.integerValue > 0
                            ? @{@"uti" : [uti copy], @"width" : turned ? h : w, @"height" : turned ? w : h} : nil;
  CFRelease(source);
  return found;
}
- (NSError *)_apxCreate:(ApxPhotoEdit *)edit {
  if (edit->_assets.count >= kMostAssets) return problem(PHPhotosErrorChangeNotSupported, @"The library is full.");
  NSData *data = _data;
  if (_image) {  // UNDOCUMENTED: a JPEG, or a PNG if some of it can be seen through
    CGImageAlphaInfo alpha = _image.CGImage ? CGImageGetAlphaInfo(_image.CGImage) : kCGImageAlphaNone;
    BOOL opaque = alpha == kCGImageAlphaNone || alpha == kCGImageAlphaNoneSkipLast || alpha == kCGImageAlphaNoneSkipFirst;
    data = opaque ? UIImageJPEGRepresentation(_image, 0.95) : UIImagePNGRepresentation(_image);
  }
  NSFileManager *files = NSFileManager.defaultManager;
  long long most = _type == PHAssetMediaTypeVideo ? kMostVideo : kMostImage, bytes = (long long)data.length;
  NSURL *from = _url.URLByResolvingSymlinksInPath;
  if (!data) {
    NSDictionary *about = [files attributesOfItemAtPath:from.path ?: @"" error:NULL];
    if (![about.fileType isEqual:NSFileTypeRegular]) return problem(PHPhotosErrorChangeNotSupported, @"There is no such file.");
    bytes = (long long)about.fileSize;
  }
  if (!bytes || bytes > most) return problem(PHPhotosErrorChangeNotSupported, @"The file is empty or too large.");
  NSString *ending = data ? nil : from.pathExtension;
  if (!ending.length) ending = _options.originalFilename.pathExtension;
  if (!ending.length) ending = [UTType typeWithIdentifier:_options.uniformTypeIdentifier ?: @""].preferredFilenameExtension;
  if (data && _type == PHAssetMediaTypeImage) {  // its first bytes say what it is
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (source) {
      ending = [UTType typeWithIdentifier:(__bridge NSString *)CGImageSourceGetType(source) ?: @""].preferredFilenameExtension ?: ending;
      CFRelease(source);
    }
  }
  if (!ending.length) ending = _type == PHAssetMediaTypeVideo ? @"mp4" : @"jpg";
  NSString *file = [_identifier stringByAppendingPathExtension:ending.lowercaseString] ?: _identifier;
  NSURL *folder = ApxPhotosFolder(), *to = [folder URLByAppendingPathComponent:file];
  [files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
  [edit->_made addObject:to];
  NSError *error = nil;
  if (data ? ![data writeToURL:to options:0 error:&error] : ![files copyItemAtURL:from toURL:to error:&error]) return error;
  NSDictionary *found = lookAt(to, _type);
  if (!found) return problem(PHPhotosErrorChangeNotSupported, @"The file is no picture or video that can be read.");
  NSDate *now = [NSDate date];
  NSMutableDictionary *record = [found mutableCopy];
  [record addEntriesFromDictionary:@{@"id" : _identifier, @"type" : @(_type), @"file" : file, @"created" : now, @"modified" : now,
                                     @"name" : _options.originalFilename ?: from.lastPathComponent ?: [@"IMG" stringByAppendingPathExtension:ending.uppercaseString]}];
  [self _apxDescribe:record];
  [edit->_assets addObject:record];
  if (_url && _options.shouldMoveFile) [edit->_gone addObject:_url];
  return nil;
}
- (NSError *)_apxApply:(ApxPhotoEdit *)edit {
  if (_creates) return [self _apxCreate:edit];
  if (_deleted) {
    NSSet *gone = [NSSet setWithArray:[_deleted valueForKey:@"localIdentifier"]];
    NSIndexSet *places = [edit->_assets indexesOfObjectsPassingTest:^BOOL(NSDictionary *r, NSUInteger i, BOOL *stop) { return [gone containsObject:r[@"id"]]; }];
    for (NSDictionary *r in [edit->_assets objectsAtIndexes:places]) {
      NSURL *url = [[PHAsset _apxWith:r] _apxURL];
      if (url) [edit->_gone addObject:url];
    }
    [edit->_assets removeObjectsAtIndexes:places];
    for (NSUInteger i = 0; i < edit->_albums.count; i++) {
      NSMutableDictionary *album = [edit->_albums[i] mutableCopy];
      album[@"assets"] = [album[@"assets"] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id one, NSDictionary *b) { return ![gone containsObject:one]; }]];
      edit->_albums[i] = album;
    }
    return nil;
  }
  NSUInteger place = placeOf(edit->_assets, _identifier);
  if (place == NSNotFound) return problem(PHPhotosErrorChangeNotSupported, @"The asset is not in the library.");
  NSMutableDictionary *record = [edit->_assets[place] mutableCopy];
  [self _apxDescribe:record];
  if ([record isEqual:edit->_assets[place]]) return nil;
  record[@"modified"] = [NSDate date];
  edit->_assets[place] = record;
  return nil;
}
@end
@implementation PHAssetCreationRequest
+ (instancetype)creationRequestForAsset { return [self _apxNew:PHAssetMediaTypeUnknown]; }
+ (BOOL)supportsAssetResourceTypes:(NSArray<NSNumber *> *)types {
  return types.count == 1 && (types[0].integerValue == PHAssetResourceTypePhoto || types[0].integerValue == PHAssetResourceTypeVideo);
}
- (BOOL)_apxTake:(PHAssetResourceType)type options:(PHAssetResourceCreationOptions *)options {
  if (_type != PHAssetMediaTypeUnknown || (type != PHAssetResourceTypePhoto && type != PHAssetResourceTypeVideo)) {
    apx_gap("Photos: an asset of several resources (only the first is kept)");
    return NO;
  }
  _type = type == PHAssetResourceTypeVideo ? PHAssetMediaTypeVideo : PHAssetMediaTypeImage;
  _options = [options copy];
  return YES;
}
- (void)addResourceWithType:(PHAssetResourceType)type data:(NSData *)data options:(PHAssetResourceCreationOptions *)options {
  if ([self _apxTake:type options:options]) _data = data;
}
- (void)addResourceWithType:(PHAssetResourceType)type fileURL:(NSURL *)url options:(PHAssetResourceCreationOptions *)options {
  if ([self _apxTake:type options:options]) _url = url;
}
@end

@implementation PHAssetCollectionChangeRequest {
  NSString *_identifier;
  BOOL _creates;
  NSArray<PHAssetCollection *> *_deleted;
  BOOL _renamed;
  NSArray<NSString *> *_seen;  // the members that the app knows of, and as it wants them
  NSMutableArray<NSString *> *_members;
  NSMutableSet<NSString *> *_added, *_removed;
}
- (instancetype)init {
  if ((self = [super init])) _added = [NSMutableSet set], _removed = [NSMutableSet set];
  return self;
}
- (void)setTitle:(NSString *)title { _title = [title copy], _renamed = YES; }
+ (instancetype)creationRequestForAssetCollectionWithTitle:(NSString *)title {
  PHAssetCollectionChangeRequest *r = [self new];
  r->_creates = YES;
  r->_identifier = [NSUUID UUID].UUIDString;
  r->_title = [title copy];
  r->_members = [NSMutableArray array];
  return r;
}
+ (void)deleteAssetCollections:(id<NSFastEnumeration>)collections {
  PHAssetCollectionChangeRequest *r = [self new];
  NSMutableArray *all = [NSMutableArray array];
  for (PHAssetCollection *c in collections) [all addObject:c];
  r->_deleted = all;
}
+ (instancetype)changeRequestForAssetCollection:(PHAssetCollection *)collection {
  return [self changeRequestForAssetCollection:collection assets:[PHAsset fetchAssetsInAssetCollection:collection options:nil]];
}
+ (instancetype)changeRequestForAssetCollection:(PHAssetCollection *)collection assets:(PHFetchResult<PHAsset *> *)assets {
  if (![collection _apxRecord]) return nil;  // of those that make themselves there is nothing to change
  PHAssetCollectionChangeRequest *r = [self new];
  r->_identifier = collection.localIdentifier;
  r->_title = collection.localizedTitle;
  r->_seen = [[(assets ?: [PHAsset fetchAssetsInAssetCollection:collection options:nil]) _apxAll] valueForKey:@"localIdentifier"];
  r->_members = [r->_seen mutableCopy];
  return r;
}
- (PHObjectPlaceholder *)placeholderForCreatedAssetCollection {
  return _creates ? [[PHObjectPlaceholder alloc] _apxInitWithIdentifier:_identifier] : nil;
}
static NSMutableArray<NSString *> *identifiers(id<NSFastEnumeration> objects) {
  NSMutableArray *all = [NSMutableArray array];
  for (PHObject *o in objects) if (o.localIdentifier) [all addObject:o.localIdentifier];
  return all;
}
- (NSMutableArray<NSString *> *)_apxAdding:(id<NSFastEnumeration>)assets {
  NSMutableArray *new = identifiers(assets);
  [_added addObjectsFromArray:new];
  [_removed minusSet:[NSSet setWithArray:new]];
  return new;
}
- (void)addAssets:(id<NSFastEnumeration>)assets {
  NSMutableArray *new = [self _apxAdding:assets];
  [new removeObjectsInArray:_members];
  [_members addObjectsFromArray:new];
}
- (void)insertAssets:(id<NSFastEnumeration>)assets atIndexes:(NSIndexSet *)indexes { [_members insertObjects:[self _apxAdding:assets] atIndexes:indexes]; }
- (void)removeAssets:(id<NSFastEnumeration>)assets {
  NSArray *gone = identifiers(assets);
  [_members removeObjectsInArray:gone];
  [_removed addObjectsFromArray:gone];
  [_added minusSet:[NSSet setWithArray:gone]];
}
- (void)removeAssetsAtIndexes:(NSIndexSet *)indexes { [_members removeObjectsAtIndexes:indexes]; }
- (void)replaceAssetsAtIndexes:(NSIndexSet *)indexes withAssets:(id<NSFastEnumeration>)assets {
  [_members replaceObjectsAtIndexes:indexes withObjects:[self _apxAdding:assets]];
}
- (void)moveAssetsAtIndexes:(NSIndexSet *)from toIndex:(NSUInteger)to {  // as documented `to` counts without those that move
  NSArray *moved = [_members objectsAtIndexes:from];
  [_members removeObjectsAtIndexes:from];
  [_members insertObjects:moved atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(to, moved.count)]];
}
// What the album has now, with this request's changes. Members that the app did not see (hidden ones, or those that its fetch
// left out) stay behind the member that they came after.
- (NSArray<NSString *> *)_apxMembersOver:(NSArray<NSString *> *)now {
  if (!_added.count && !_removed.count && [_members isEqual:_seen]) return now;
  NSSet *there = [NSSet setWithArray:now], *seen = [NSSet setWithArray:_seen ?: @[]];
  NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSet];
  for (NSString *one in _members)
    if (![seen containsObject:one] || [there containsObject:one] || [_added containsObject:one]) [all addObject:one];
  NSUInteger after = 0;
  for (NSString *one in now) {
    NSUInteger place = [all indexOfObject:one];
    if (place != NSNotFound) after = place + 1;
    else if (![seen containsObject:one] && ![_removed containsObject:one]) [all insertObject:one atIndex:after++];
  }
  return all.array;
}
- (NSError *)_apxApply:(ApxPhotoEdit *)edit {
  if (_deleted) {
    for (PHAssetCollection *c in _deleted) {
      NSUInteger place = placeOf(edit->_albums, c.localIdentifier);
      if (place != NSNotFound) [edit->_albums removeObjectAtIndex:place];
    }
    return nil;
  }
  NSSet *there = [NSSet setWithArray:[edit->_assets valueForKey:@"id"]];
  NSUInteger place = placeOf(edit->_albums, _identifier);
  if (!_creates && place == NSNotFound) return problem(PHPhotosErrorChangeNotSupported, @"The album is not in the library.");
  NSMutableDictionary *record = _creates ? [@{@"id" : _identifier, @"created" : [NSDate date]} mutableCopy] : [edit->_albums[place] mutableCopy];
  NSMutableOrderedSet *members = [NSMutableOrderedSet orderedSetWithArray:_creates ? _members : [self _apxMembersOver:record[@"assets"] ?: @[]]];
  [members intersectSet:there];
  if (_creates || _renamed) record[@"title"] = _title ?: @"";
  record[@"assets"] = members.array;
  if (_creates) [edit->_albums addObject:record];
  else edit->_albums[place] = record;
  return nil;
}
@end

// ---- The library ----
static PHAuthorizationStatus statusOf(NSInteger a) {
  return !a ? PHAuthorizationStatusNotDetermined : a < 0 ? PHAuthorizationStatusDenied
      : a == 2 ? PHAuthorizationStatusLimited : PHAuthorizationStatusAuthorized;
}
@implementation PHPhotoLibrary {
  NSHashTable<id<PHPhotoLibraryChangeObserver>> *_observers;  // under @synchronized of the library
}
+ (PHPhotoLibrary *)sharedPhotoLibrary {
  static PHPhotoLibrary *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [self new]; });
  return shared;
}
+ (PHAuthorizationStatus)authorizationStatusForAccessLevel:(PHAccessLevel)level {
  NSInteger all = ApxPermission(@"photos");
  if (level != PHAccessLevelAddOnly) return statusOf(all);
  return statusOf(all > 0 ? 1 : ApxPermission(@"photos-add") ?: all);
}
+ (PHAuthorizationStatus)authorizationStatus {  // does not know "limited"
  PHAuthorizationStatus s = [self authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
  return s == PHAuthorizationStatusLimited ? PHAuthorizationStatusAuthorized : s;
}
+ (void)requestAuthorizationForAccessLevel:(PHAccessLevel)level handler:(void (^)(PHAuthorizationStatus))handler {
  void (^done)(NSInteger) = ^(NSInteger a) {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      if (handler) handler([self authorizationStatusForAccessLevel:level]);
    });
  };
  if (level == PHAccessLevelAddOnly) {
    if ([self authorizationStatusForAccessLevel:level] != PHAuthorizationStatusNotDetermined) done(0);
    else ApxPermissionAskSimple(@"photos-add", @"NSPhotoLibraryAddUsageDescription", @"Add to your Photos", done);
    return;
  }
  ApxPermissionAsk(@"photos", @"NSPhotoLibraryUsageDescription",
                   [NSString stringWithFormat:@"“%@” Would Like to Access Your Photo Library", ApxAppName()],
                   ApxUsage(@"NSPhotoLibraryUsageDescription"),
                   @[ @"Limit Access…", @"Allow Full Access", @"Don’t Allow" ], @[ @2, @1, @-1 ], done);
}
+ (void)requestAuthorization:(void (^)(PHAuthorizationStatus))handler {
  [self requestAuthorizationForAccessLevel:PHAccessLevelReadWrite handler:^(PHAuthorizationStatus s) {
    if (handler) handler([self authorizationStatus]);
  }];
}

// Asks if nobody has: for the right to add if the app says what for, and otherwise for all.
- (void)_apxAllowed:(void (^)(PHAuthorizationStatus))then {
  if ([PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly] != PHAuthorizationStatusNotDetermined)
    return then([PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly]);
  [PHPhotoLibrary requestAuthorizationForAccessLevel:ApxUsage(@"NSPhotoLibraryAddUsageDescription") ? PHAccessLevelAddOnly : PHAccessLevelReadWrite
                                             handler:^(PHAuthorizationStatus s) { then(s); }];
}
- (BOOL)_apxPerform:(dispatch_block_t)block may:(PHAuthorizationStatus)add error:(NSError **)error {
  NSMutableDictionary *mine = NSThread.currentThread.threadDictionary;
  NSArray *outer = mine[kRequests];
  NSMutableArray<PHChangeRequest *> *requests = [NSMutableArray array];
  mine[kRequests] = requests;
  @try {
    block();
  } @finally {
    mine[kRequests] = outer;
  }
  if (!requests.count) return YES;
  PHAuthorizationStatus all = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
  BOOL may = all == PHAuthorizationStatusAuthorized || all == PHAuthorizationStatusLimited;
  if (!may) may = add == PHAuthorizationStatusAuthorized && ![[requests valueForKey:@"_apxAdds"] containsObject:@NO];
  NSError *failed = may ? nil : problem(PHPhotosErrorAccessUserDenied, nil);
  ApxPhotoEdit *edit = [ApxPhotoEdit new];
  NSDictionary *before, *after;
  @synchronized(self) {  // one block of changes at a time; the lock of the store is not held while files are copied
    before = ApxPhotos();
    edit->_assets = [before[@"assets"] mutableCopy];
    edit->_albums = [before[@"albums"] mutableCopy];
    edit->_made = [NSMutableArray array];
    edit->_gone = [NSMutableArray array];
    for (int others = 0; others < 2; others++)  // an album may take what is only made after it was asked to
      for (PHChangeRequest *r in requests)
        @autoreleasepool { if (!failed && r._apxAdds == !others) failed = [r _apxApply:edit]; }
    after = @{@"assets" : edit->_assets, @"albums" : edit->_albums};
    if (!failed) {
      os_unfair_lock_lock(&ApxPhotosLock);
      if (!ApxPhotosReplace(after)) failed = problem(PHPhotosErrorInternalError, @"The library could not be saved.");
      os_unfair_lock_unlock(&ApxPhotosLock);
    }
  }
  for (NSURL *url in failed ? edit->_made : edit->_gone) [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
  if (error) *error = failed;
  if (failed) return NO;
  NSArray *told;
  @synchronized(self) { told = _observers.allObjects; }
  if (told.count) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("apksim.photos.observers", DISPATCH_QUEUE_SERIAL); });
    PHChange *change = [[PHChange alloc] _apxFrom:before to:after];
    dispatch_async(queue, ^{ for (id<PHPhotoLibraryChangeObserver> o in told) [o photoLibraryDidChange:change]; });
  }
  return YES;
}
- (BOOL)performChangesAndWait:(dispatch_block_t)block error:(NSError **)error {
  __block PHAuthorizationStatus may = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
  if (may == PHAuthorizationStatusNotDetermined && !NSThread.isMainThread) {  // the main thread shows the question
    dispatch_semaphore_t answered = dispatch_semaphore_create(0);
    [self _apxAllowed:^(PHAuthorizationStatus s) {
      may = s;
      dispatch_semaphore_signal(answered);
    }];
    dispatch_semaphore_wait(answered, DISPATCH_TIME_FOREVER);
  }
  return [self _apxPerform:block may:may error:error];
}
- (void)performChanges:(dispatch_block_t)block completionHandler:(void (^)(BOOL, NSError *))handler {
  [self _apxAllowed:^(PHAuthorizationStatus s) {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      NSError *error = nil;
      BOOL fine = [self _apxPerform:block may:s error:&error];
      if (handler) handler(fine, error);
    });
  }];
}
- (void)registerChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer {
  @synchronized(self) {
    if (!_observers) _observers = [NSHashTable weakObjectsHashTable];
    if (observer) [_observers addObject:observer];
  }
}
- (void)unregisterChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer { @synchronized(self) { [_observers removeObject:observer]; } }
@end

// ---- The files of an asset ----
@implementation PHAssetResource {
 @package
  PHAsset *_asset;
}
+ (NSArray<PHAssetResource *> *)assetResourcesForAsset:(PHAsset *)asset {
  if (![asset _apxRecord]) return @[];
  PHAssetResource *r = [self new];
  r->_asset = asset;
  return @[ r ];
}
- (PHAssetResourceType)type { return _asset.mediaType == PHAssetMediaTypeVideo ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto; }
- (NSString *)assetLocalIdentifier { return _asset.localIdentifier; }
- (NSString *)uniformTypeIdentifier { return [_asset _apxRecord][@"uti"]; }
- (NSString *)originalFilename { return [_asset _apxRecord][@"name"]; }
@end
@implementation PHAssetResourceRequestOptions
@end
@implementation PHAssetResourceManager
+ (PHAssetResourceManager *)defaultManager {
  static PHAssetResourceManager *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [self new]; });
  return shared;
}
- (PHAssetResourceDataRequestID)requestDataForAssetResource:(PHAssetResource *)resource
                                                    options:(PHAssetResourceRequestOptions *)options
                                        dataReceivedHandler:(void (^)(NSData *))received
                                          completionHandler:(void (^)(NSError *))done {
  static _Atomic PHAssetResourceDataRequestID last;
  NSURL *url = [resource->_asset _apxURL];
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSError *error = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&error];
    if (data) received(data);
    done(data ? nil : error);
  });
  return ++last;
}
- (void)cancelDataRequest:(PHAssetResourceDataRequestID)request {}  // it has all been read by then
- (void)writeDataForAssetResource:(PHAssetResource *)resource toFile:(NSURL *)file
                          options:(PHAssetResourceRequestOptions *)options completionHandler:(void (^)(NSError *))done {
  NSURL *url = [resource->_asset _apxURL];
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSError *error = nil;
    BOOL fine = [NSFileManager.defaultManager copyItemAtURL:url toURL:file error:&error];
    done(fine ? nil : error);
  });
}
@end

// ---- UIKit's short ways ----
// `selector` has the object, the error and the context for arguments, as documented.
static void add(id object, id target, SEL selector, void *context, void (^change)(void)) {
  [PHPhotoLibrary.sharedPhotoLibrary performChanges:change completionHandler:^(BOOL fine, NSError *error) {
    if (!target || !selector) return;
    dispatch_async(dispatch_get_main_queue(), ^{
      ((void (*)(id, SEL, id, NSError *, void *))objc_msgSend)(target, selector, object, fine ? nil : error, context);
    });
  }];
}
void UIImageWriteToSavedPhotosAlbum(UIImage *image, id target, SEL selector, void *context) {
  add(image, target, selector, context, ^{ [PHAssetChangeRequest creationRequestForAssetFromImage:image]; });
}
BOOL UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(NSString *path) { return path && lookAt([NSURL fileURLWithPath:path], PHAssetMediaTypeVideo); }
void UISaveVideoAtPathToSavedPhotosAlbum(NSString *path, id target, SEL selector, void *context) {
  if (path) add(path, target, selector, context, ^{ [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:[NSURL fileURLWithPath:path]]; });
}
