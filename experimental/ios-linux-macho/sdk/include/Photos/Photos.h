#ifndef APX_PHOTOS_H
#define APX_PHOTOS_H
#import <CoreLocation/CoreLocation.h>
#import <UIKit/UIKit.h>
// A photo library with nothing in it: the permission is asked for as on a phone, then there are no assets, and changes
// fail.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const PHPhotosErrorDomain;
typedef NS_ERROR_ENUM(PHPhotosErrorDomain, PHPhotosError) {
  PHPhotosErrorInternalError = -1,
  PHPhotosErrorUserCancelled = 3072,
  PHPhotosErrorLibraryVolumeOffline = 3114,
  PHPhotosErrorChangeNotSupported = 3300,
  PHPhotosErrorAccessRestricted = 3310,
  PHPhotosErrorAccessUserDenied = 3311,
};
typedef NS_ENUM(NSInteger, PHAuthorizationStatus) {
  PHAuthorizationStatusNotDetermined = 0,
  PHAuthorizationStatusRestricted,
  PHAuthorizationStatusDenied,
  PHAuthorizationStatusAuthorized,
  PHAuthorizationStatusLimited,
};
typedef NS_ENUM(NSInteger, PHAccessLevel) { PHAccessLevelAddOnly = 1, PHAccessLevelReadWrite = 2 };
typedef NS_ENUM(NSInteger, PHAssetMediaType) {
  PHAssetMediaTypeUnknown = 0,
  PHAssetMediaTypeImage = 1,
  PHAssetMediaTypeVideo = 2,
  PHAssetMediaTypeAudio = 3,
};
typedef NS_ENUM(NSInteger, PHAssetCollectionType) {
  PHAssetCollectionTypeAlbum = 1,
  PHAssetCollectionTypeSmartAlbum = 2
};
typedef NS_ENUM(NSInteger, PHAssetCollectionSubtype) {
  PHAssetCollectionSubtypeAlbumRegular = 2,
  PHAssetCollectionSubtypeSmartAlbumGeneric = 200,
  PHAssetCollectionSubtypeSmartAlbumFavorites = 203,
  PHAssetCollectionSubtypeSmartAlbumRecentlyAdded = 206,
  PHAssetCollectionSubtypeSmartAlbumUserLibrary = 209,
  PHAssetCollectionSubtypeAny = NSIntegerMax,
};
typedef NS_ENUM(NSInteger, PHImageContentMode) {
  PHImageContentModeAspectFit = 0,
  PHImageContentModeAspectFill = 1,
  PHImageContentModeDefault = PHImageContentModeAspectFit,
};
typedef NS_ENUM(NSInteger, PHImageRequestOptionsDeliveryMode) {
  PHImageRequestOptionsDeliveryModeOpportunistic = 0,
  PHImageRequestOptionsDeliveryModeHighQualityFormat = 1,
  PHImageRequestOptionsDeliveryModeFastFormat = 2,
};
typedef NS_ENUM(NSInteger, PHImageRequestOptionsResizeMode) {
  PHImageRequestOptionsResizeModeNone = 0,
  PHImageRequestOptionsResizeModeFast,
  PHImageRequestOptionsResizeModeExact,
};
@interface PHObject : NSObject <NSCopying>
@property (nonatomic, copy, readonly) NSString *localIdentifier;
@end
@interface PHFetchOptions : NSObject <NSCopying>
@property (nonatomic, nullable) NSPredicate *predicate;
@property (nonatomic, nullable) NSArray<NSSortDescriptor *> *sortDescriptors;
@property (nonatomic) BOOL includeHiddenAssets;
@property (nonatomic) NSUInteger fetchLimit;
@end
@interface PHFetchResult<__covariant ObjectType> : NSObject <NSCopying, NSFastEnumeration>
@property (readonly) NSUInteger count;
- (ObjectType)objectAtIndex:(NSUInteger)index;
- (ObjectType)objectAtIndexedSubscript:(NSUInteger)idx;
- (BOOL)containsObject:(ObjectType)anObject;
- (NSUInteger)indexOfObject:(ObjectType)anObject;
@property (nonatomic, readonly, nullable) ObjectType firstObject;
@property (nonatomic, readonly, nullable) ObjectType lastObject;
- (NSArray<ObjectType> *)objectsAtIndexes:(NSIndexSet *)indexes;
- (void)enumerateObjectsUsingBlock:(void (^)(ObjectType obj, NSUInteger idx, BOOL *stop))block;
- (NSUInteger)countOfAssetsWithMediaType:(PHAssetMediaType)mediaType;
@end
@interface PHAsset : PHObject
@property (nonatomic, readonly) PHAssetMediaType mediaType;
@property (nonatomic, readonly) NSUInteger pixelWidth, pixelHeight;
@property (nonatomic, readonly, nullable) NSDate *creationDate, *modificationDate;
@property (nonatomic, readonly, nullable) CLLocation *location;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly, getter=isFavorite) BOOL favorite;
+ (PHFetchResult<PHAsset *> *)fetchAssetsWithOptions:(nullable PHFetchOptions *)options;
+ (PHFetchResult<PHAsset *> *)fetchAssetsWithMediaType:(PHAssetMediaType)mediaType
                                               options:(nullable PHFetchOptions *)options;
+ (PHFetchResult<PHAsset *> *)fetchAssetsWithLocalIdentifiers:(NSArray<NSString *> *)identifiers
                                                       options:(nullable PHFetchOptions *)options;
@end
@interface PHCollection : PHObject
@property (nonatomic, readonly, nullable) NSString *localizedTitle;
@end
@interface PHAssetCollection : PHCollection
@property (nonatomic, readonly) PHAssetCollectionType assetCollectionType;
@property (nonatomic, readonly) NSUInteger estimatedAssetCount;
+ (PHFetchResult<PHAssetCollection *> *)fetchAssetCollectionsWithType:(PHAssetCollectionType)type
                                                              subtype:(PHAssetCollectionSubtype)subtype
                                                              options:(nullable PHFetchOptions *)options;
@end
@interface PHAsset (Collections)
+ (PHFetchResult<PHAsset *> *)fetchAssetsInAssetCollection:(PHAssetCollection *)collection
                                                   options:(nullable PHFetchOptions *)options;
@end
@interface PHObjectPlaceholder : PHObject
@end
@interface PHAssetChangeRequest : NSObject
+ (instancetype)creationRequestForAssetFromImage:(UIImage *)image;
+ (nullable instancetype)creationRequestForAssetFromImageAtFileURL:(NSURL *)fileURL;
+ (nullable instancetype)creationRequestForAssetFromVideoAtFileURL:(NSURL *)fileURL;
+ (void)deleteAssets:(id<NSFastEnumeration>)assets;
@property (nonatomic, readonly, nullable) PHObjectPlaceholder *placeholderForCreatedAsset;
@end
// The library here never changes from outside, so no observer is told of one.
@interface PHObjectChangeDetails<ObjectType : PHObject *> : NSObject
@property (atomic, strong, readonly) ObjectType objectBeforeChanges;
@property (atomic, strong, readonly, nullable) ObjectType objectAfterChanges;
@property (atomic, readonly) BOOL assetContentChanged;
@property (atomic, readonly) BOOL objectWasDeleted;
@end
@interface PHFetchResultChangeDetails<ObjectType : PHObject *> : NSObject
@property (atomic, strong, readonly) PHFetchResult<ObjectType> *fetchResultBeforeChanges;
@property (atomic, strong, readonly) PHFetchResult<ObjectType> *fetchResultAfterChanges;
@property (atomic, assign, readonly) BOOL hasIncrementalChanges;
@property (atomic, strong, readonly, nullable) NSIndexSet *removedIndexes, *insertedIndexes, *changedIndexes;
@property (atomic, strong, readonly) NSArray<ObjectType> *removedObjects, *insertedObjects, *changedObjects;
@property (atomic, assign, readonly) BOOL hasMoves;
- (void)enumerateMovesWithBlock:(void (^)(NSUInteger fromIndex, NSUInteger toIndex))handler;
+ (instancetype)changeDetailsFromFetchResult:(PHFetchResult<ObjectType> *)fromResult
                               toFetchResult:(PHFetchResult<ObjectType> *)toResult
                              changedObjects:(NSArray<ObjectType> *)changedObjects;
@end
@interface PHChange : NSObject
- (nullable PHObjectChangeDetails *)changeDetailsForObject:(PHObject *)object NS_REFINED_FOR_SWIFT;
- (nullable PHFetchResultChangeDetails *)changeDetailsForFetchResult:(PHFetchResult *)object NS_REFINED_FOR_SWIFT;
@end
@protocol PHPhotoLibraryChangeObserver <NSObject>
- (void)photoLibraryDidChange:(PHChange *)changeInstance;
@end
@interface PHPhotoLibrary : NSObject
+ (PHPhotoLibrary *)sharedPhotoLibrary;
+ (PHAuthorizationStatus)authorizationStatusForAccessLevel:(PHAccessLevel)accessLevel;
+ (void)requestAuthorizationForAccessLevel:(PHAccessLevel)accessLevel
                                   handler:(void (^)(PHAuthorizationStatus status))handler;
+ (PHAuthorizationStatus)authorizationStatus;
+ (void)requestAuthorization:(void (^)(PHAuthorizationStatus status))handler;
- (void)performChanges:(dispatch_block_t)changeBlock
     completionHandler:(nullable void (^)(BOOL success, NSError *_Nullable error))completionHandler;
- (BOOL)performChangesAndWait:(dispatch_block_t)changeBlock error:(NSError *_Nullable *_Nullable)error;
- (void)registerChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer;
- (void)unregisterChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer;
@end
typedef int32_t PHImageRequestID;
static const PHImageRequestID PHInvalidImageRequestID = 0;
FOUNDATION_EXPORT CGSize const PHImageManagerMaximumSize;
FOUNDATION_EXPORT NSString *const PHImageErrorKey, *const PHImageResultIsDegradedKey, *const PHImageCancelledKey,
    *const PHImageResultIsInCloudKey, *const PHImageResultRequestIDKey;
FOUNDATION_EXPORT NSString *const PHLivePhotoInfoErrorKey, *const PHLivePhotoInfoIsDegradedKey,
    *const PHLivePhotoInfoCancelledKey, *const PHLivePhotoShouldRenderAtPlaybackTime,
    *const PHContentEditingInputErrorKey, *const PHContentEditingInputCancelledKey,
    *const PHContentEditingInputResultIsInCloudKey, *const PHLocalIdentifiersErrorKey, *const PHLocalIdentifierNotFound;
@interface PHImageRequestOptions : NSObject <NSCopying>
@property (nonatomic) PHImageRequestOptionsDeliveryMode deliveryMode;
@property (nonatomic) PHImageRequestOptionsResizeMode resizeMode;
@property (nonatomic, getter=isNetworkAccessAllowed) BOOL networkAccessAllowed;
@property (nonatomic, getter=isSynchronous) BOOL synchronous;
@end
@interface PHImageManager : NSObject
+ (PHImageManager *)defaultManager;
- (PHImageRequestID)requestImageForAsset:(PHAsset *)asset
                              targetSize:(CGSize)targetSize
                             contentMode:(PHImageContentMode)contentMode
                                 options:(nullable PHImageRequestOptions *)options
                           resultHandler:
                               (void (^)(UIImage *_Nullable result, NSDictionary *_Nullable info))resultHandler;
- (void)cancelImageRequest:(PHImageRequestID)requestID;
@end
@interface PHCachingImageManager : PHImageManager
- (void)startCachingImagesForAssets:(NSArray<PHAsset *> *)assets
                         targetSize:(CGSize)targetSize
                        contentMode:(PHImageContentMode)contentMode
                            options:(nullable PHImageRequestOptions *)options;
- (void)stopCachingImagesForAllAssets;
@end
NS_ASSUME_NONNULL_END
#endif
