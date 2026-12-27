#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import "ApxSystem_Private.h"

NSErrorDomain const PHPhotosErrorDomain = @"PHPhotosErrorDomain";
CGSize const PHImageManagerMaximumSize = {-1, -1};
NSString *const PHImageErrorKey = @"PHImageErrorKey", *const PHImageResultIsDegradedKey = @"PHImageResultIsDegradedKey",
                *const PHImageCancelledKey = @"PHImageCancelledKey",
                *const PHImageResultIsInCloudKey = @"PHImageResultIsInCloudKey",
                *const PHImageResultRequestIDKey = @"PHImageResultRequestIDKey";
NSString *const PHLivePhotoInfoErrorKey = @"PHLivePhotoInfoErrorKey",
                *const PHLivePhotoInfoIsDegradedKey = @"PHLivePhotoInfoIsDegradedKey",
                *const PHLivePhotoInfoCancelledKey = @"PHLivePhotoInfoCancelledKey",
                *const PHLivePhotoShouldRenderAtPlaybackTime = @"PHLivePhotoShouldRenderAtPlaybackTime",
                *const PHContentEditingInputErrorKey = @"PHContentEditingInputErrorKey",
                *const PHContentEditingInputCancelledKey = @"PHContentEditingInputCancelledKey",
                *const PHContentEditingInputResultIsInCloudKey = @"PHContentEditingInputResultIsInCloudKey",
                *const PHLocalIdentifiersErrorKey = @"PHLocalIdentifiersErrorKey",
                *const PHLocalIdentifierNotFound = @"PHLocalIdentifierNotFound";

@implementation PHObject
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@implementation PHFetchOptions
- (id)copyWithZone:(NSZone *)zone {
  PHFetchOptions *o = [PHFetchOptions new];
  o.predicate = _predicate;
  o.sortDescriptors = _sortDescriptors;
  o.includeHiddenAssets = _includeHiddenAssets;
  o.fetchLimit = _fetchLimit;
  return o;
}
@end
@implementation PHFetchResult {
  NSArray *_all;
}
- (instancetype)init {
  if ((self = [super init])) _all = @[];
  return self;
}
- (NSUInteger)count { return _all.count; }
- (id)objectAtIndex:(NSUInteger)i { return _all[i]; }
- (id)objectAtIndexedSubscript:(NSUInteger)i { return _all[i]; }
- (BOOL)containsObject:(id)o { return [_all containsObject:o]; }
- (NSUInteger)indexOfObject:(id)o { return [_all indexOfObject:o]; }
- (id)firstObject { return _all.firstObject; }
- (id)lastObject { return _all.lastObject; }
- (NSArray *)objectsAtIndexes:(NSIndexSet *)indexes { return [_all objectsAtIndexes:indexes]; }
- (void)enumerateObjectsUsingBlock:(void (^)(id, NSUInteger, BOOL *))block { [_all enumerateObjectsUsingBlock:block]; }
- (NSUInteger)countOfAssetsWithMediaType:(PHAssetMediaType)type { return 0; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id __unsafe_unretained[])buffer
                                    count:(NSUInteger)n {
  return [_all countByEnumeratingWithState:state objects:buffer count:n];
}
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
static PHFetchResult *nothing(void) {
  apx_log("Photos: the library of this phone is empty");
  return [PHFetchResult new];
}
@implementation PHAsset
+ (PHFetchResult *)fetchAssetsWithOptions:(PHFetchOptions *)options { return nothing(); }
+ (PHFetchResult *)fetchAssetsWithMediaType:(PHAssetMediaType)type options:(PHFetchOptions *)options {
  return nothing();
}
+ (PHFetchResult *)fetchAssetsWithLocalIdentifiers:(NSArray *)identifiers options:(PHFetchOptions *)options {
  return nothing();
}
+ (PHFetchResult *)fetchAssetsInAssetCollection:(PHAssetCollection *)collection options:(PHFetchOptions *)options {
  return nothing();
}
@end
@implementation PHCollection
@end
@implementation PHAssetCollection
+ (PHFetchResult *)fetchAssetCollectionsWithType:(PHAssetCollectionType)type
                                         subtype:(PHAssetCollectionSubtype)subtype
                                         options:(PHFetchOptions *)options {
  return nothing();
}
@end
@implementation PHObjectPlaceholder
@end

// ---- The library ----
static BOOL gChanges;  // something was asked for in the block that runs
@implementation PHAssetChangeRequest
+ (instancetype)creationRequestForAssetFromImage:(UIImage *)image {
  gChanges = YES;
  return [self new];
}
+ (instancetype)creationRequestForAssetFromImageAtFileURL:(NSURL *)url {
  gChanges = YES;
  return [self new];
}
+ (instancetype)creationRequestForAssetFromVideoAtFileURL:(NSURL *)url {
  gChanges = YES;
  return [self new];
}
+ (void)deleteAssets:(id<NSFastEnumeration>)assets { gChanges = YES; }
@end
static PHAuthorizationStatus statusOf(NSInteger a) {
  return !a ? PHAuthorizationStatusNotDetermined : a < 0 ? PHAuthorizationStatusDenied
      : a == 2 ? PHAuthorizationStatusLimited : PHAuthorizationStatusAuthorized;
}
@implementation PHObjectChangeDetails
@end
@implementation PHFetchResultChangeDetails
+ (instancetype)changeDetailsFromFetchResult:(PHFetchResult *)from toFetchResult:(PHFetchResult *)to changedObjects:(NSArray *)changed {
  PHFetchResultChangeDetails *d = [self new];
  NSMutableArray *before = [NSMutableArray array], *after = [NSMutableArray array];
  for (id o in from) [before addObject:o];
  for (id o in to) [after addObject:o];
  d->_fetchResultBeforeChanges = from;
  d->_fetchResultAfterChanges = to;
  d->_hasIncrementalChanges = YES;
  d->_removedIndexes = [before indexesOfObjectsPassingTest:^BOOL(id o, NSUInteger i, BOOL *stop) { return ![after containsObject:o]; }];
  d->_insertedIndexes = [after indexesOfObjectsPassingTest:^BOOL(id o, NSUInteger i, BOOL *stop) { return ![before containsObject:o]; }];
  d->_changedIndexes = [after indexesOfObjectsPassingTest:^BOOL(id o, NSUInteger i, BOOL *stop) {
    return [before containsObject:o] && [changed containsObject:o];
  }];
  d->_removedObjects = [before objectsAtIndexes:d->_removedIndexes];
  d->_insertedObjects = [after objectsAtIndexes:d->_insertedIndexes];
  d->_changedObjects = [after objectsAtIndexes:d->_changedIndexes];
  return d;
}
- (void)enumerateMovesWithBlock:(void (^)(NSUInteger, NSUInteger))handler {
}
@end
@implementation PHChange
- (PHObjectChangeDetails *)changeDetailsForObject:(PHObject *)object { return nil; }
- (PHFetchResultChangeDetails *)changeDetailsForFetchResult:(PHFetchResult *)result { return nil; }
@end
@implementation PHPhotoLibrary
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
- (BOOL)performChangesAndWait:(dispatch_block_t)block error:(NSError **)error {
  @synchronized(self) {
    gChanges = NO;
    block();
    PHAuthorizationStatus may = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
    BOOL denied = may == PHAuthorizationStatusDenied;
    if (gChanges && !denied) apx_gap("Photos: changing the library (it fails)");
    if (error)
      *error = !gChanges
                   ? nil
                   : [NSError errorWithDomain:PHPhotosErrorDomain
                                         code:denied ? PHPhotosErrorAccessUserDenied : PHPhotosErrorChangeNotSupported
                                     userInfo:nil];
    return !gChanges;
  }
}
- (void)performChanges:(dispatch_block_t)block completionHandler:(void (^)(BOOL, NSError *))handler {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSError *error = nil;
    BOOL fine = [self performChangesAndWait:block error:&error];
    if (handler) handler(fine, error);
  });
}
- (void)registerChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer {}  // it never changes
- (void)unregisterChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer {}
@end
@implementation PHImageRequestOptions
- (id)copyWithZone:(NSZone *)zone {
  PHImageRequestOptions *o = [PHImageRequestOptions new];
  o.deliveryMode = _deliveryMode;
  o.resizeMode = _resizeMode;
  o.networkAccessAllowed = _networkAccessAllowed;
  o.synchronous = _synchronous;
  return o;
}
@end
@implementation PHImageManager
+ (PHImageManager *)defaultManager {
  static PHImageManager *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [self new]; });
  return shared;
}
- (PHImageRequestID)requestImageForAsset:(PHAsset *)asset
                              targetSize:(CGSize)size
                             contentMode:(PHImageContentMode)mode
                                 options:(PHImageRequestOptions *)options
                           resultHandler:(void (^)(UIImage *, NSDictionary *))handler {
  static _Atomic PHImageRequestID last;
  PHImageRequestID i = ++last;
  NSDictionary *info = @{
    PHImageResultRequestIDKey : @(i),
    PHImageErrorKey : [NSError errorWithDomain:PHPhotosErrorDomain code:PHPhotosErrorInternalError userInfo:nil]
  };
  if (options.synchronous) handler(nil, info);
  else ApxOnMain(^{ handler(nil, info); });
  return i;
}
- (void)cancelImageRequest:(PHImageRequestID)i {}
@end
@implementation PHCachingImageManager
- (void)startCachingImagesForAssets:(NSArray *)assets targetSize:(CGSize)size contentMode:(PHImageContentMode)mode
                            options:(PHImageRequestOptions *)options {}
- (void)stopCachingImagesForAllAssets {}
@end

// ---- The picker ----
@implementation PHPickerFilter {
  NSString *_name;
}
+ (PHPickerFilter *)_apxNamed:(NSString *)name {
  PHPickerFilter *f = [self new];
  f->_name = name;
  return f;
}
+ (PHPickerFilter *)imagesFilter { return [self _apxNamed:@"images"]; }
+ (PHPickerFilter *)videosFilter { return [self _apxNamed:@"videos"]; }
+ (PHPickerFilter *)livePhotosFilter { return [self _apxNamed:@"live photos"]; }
+ (PHPickerFilter *)anyFilterMatchingSubfilters:(NSArray *)filters {
  return [self _apxNamed:[[filters valueForKey:@"description"] componentsJoinedByString:@", "]];
}
- (NSString *)description { return _name; }
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@implementation PHPickerConfiguration
- (instancetype)init {
  if ((self = [super init])) {
    _selectionLimit = 1;
    _preselectedAssetIdentifiers = @[];
  }
  return self;
}
- (instancetype)initWithPhotoLibrary:(PHPhotoLibrary *)library { return [self init]; }
- (id)copyWithZone:(NSZone *)zone {
  PHPickerConfiguration *c = [PHPickerConfiguration new];
  c.preferredAssetRepresentationMode = _preferredAssetRepresentationMode;
  c.selectionLimit = _selectionLimit;
  c.filter = _filter;
  c.preselectedAssetIdentifiers = _preselectedAssetIdentifiers;
  return c;
}
@end
@implementation PHPickerResult
@end
@implementation PHPickerViewController
- (instancetype)initWithConfiguration:(PHPickerConfiguration *)configuration {
  if ((self = [super initWithNibName:nil bundle:nil])) _configuration = [configuration copy];
  return self;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  apx_gap("PHPickerViewController (its library is empty: Cancel is all there is)");
  __weak PHPickerViewController *weak = self;
  ApxPlaceholder(self, @"Photos", @"Cancel", nil, @"No Photos", ^{ [weak.delegate picker:weak didFinishPicking:@[]]; });
}
@end
