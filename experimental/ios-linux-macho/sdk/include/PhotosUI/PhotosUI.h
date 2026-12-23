#ifndef APX_PHOTOSUI_H
#define APX_PHOTOSUI_H
#import <Foundation/NSItemProvider.h>
#import <Photos/Photos.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, PHPickerConfigurationAssetRepresentationMode) {
  PHPickerConfigurationAssetRepresentationModeAutomatic = 0,
  PHPickerConfigurationAssetRepresentationModeCurrent = 1,
  PHPickerConfigurationAssetRepresentationModeCompatible = 2,
};
@interface PHPickerFilter : NSObject <NSCopying>
@property (class, nonatomic, readonly) PHPickerFilter *imagesFilter;
@property (class, nonatomic, readonly) PHPickerFilter *videosFilter;
@property (class, nonatomic, readonly) PHPickerFilter *livePhotosFilter;
+ (PHPickerFilter *)anyFilterMatchingSubfilters:(NSArray<PHPickerFilter *> *)subfilters;
@end
@interface PHPickerConfiguration : NSObject <NSCopying>
- (instancetype)initWithPhotoLibrary:(PHPhotoLibrary *)photoLibrary;
@property (nonatomic) PHPickerConfigurationAssetRepresentationMode preferredAssetRepresentationMode;
@property (nonatomic) NSInteger selectionLimit;
@property (nonatomic, copy, nullable) PHPickerFilter *filter;
@property (nonatomic, copy) NSArray<NSString *> *preselectedAssetIdentifiers;
@end
@interface PHPickerResult : NSObject
@property (nonatomic, readonly, nullable) NSItemProvider *itemProvider;
@property (nonatomic, readonly, nullable) NSString *assetIdentifier;
@end
@class PHPickerViewController;
@protocol PHPickerViewControllerDelegate <NSObject>
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results;
@end
@interface PHPickerViewController : UIViewController  // an empty library; Cancel ends it with no results
- (instancetype)initWithConfiguration:(PHPickerConfiguration *)configuration;
@property (nonatomic, copy, readonly) PHPickerConfiguration *configuration;
@property (nonatomic, weak, nullable) id<PHPickerViewControllerDelegate> delegate;
@end
NS_ASSUME_NONNULL_END
#endif
