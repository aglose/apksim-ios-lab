#ifndef APX_UIIMAGEPICKERCONTROLLER_H
#define APX_UIIMAGEPICKERCONTROLLER_H
#import <UIKit/UINavigationController.h>
@class UIImagePickerController;
typedef NS_ENUM(NSInteger, UIImagePickerControllerSourceType) {
  UIImagePickerControllerSourceTypePhotoLibrary, UIImagePickerControllerSourceTypeCamera,
  UIImagePickerControllerSourceTypeSavedPhotosAlbum,
};
typedef NS_ENUM(NSInteger, UIImagePickerControllerCameraDevice) {
  UIImagePickerControllerCameraDeviceRear, UIImagePickerControllerCameraDeviceFront,
};
typedef NSString *UIImagePickerControllerInfoKey NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UIImagePickerControllerInfoKey const UIImagePickerControllerMediaType, UIImagePickerControllerOriginalImage,
    UIImagePickerControllerEditedImage, UIImagePickerControllerCropRect, UIImagePickerControllerMediaURL,
    UIImagePickerControllerReferenceURL, UIImagePickerControllerMediaMetadata, UIImagePickerControllerImageURL;
@protocol UIImagePickerControllerDelegate <NSObject>
@optional
- (void)imagePickerController:(UIImagePickerController *)picker
    didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info;
- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker;
@end
@interface UIImagePickerController : UINavigationController
+ (BOOL)isSourceTypeAvailable:(UIImagePickerControllerSourceType)sourceType;
+ (NSArray<NSString *> *)availableMediaTypesForSourceType:(UIImagePickerControllerSourceType)sourceType;
+ (BOOL)isCameraDeviceAvailable:(UIImagePickerControllerCameraDevice)cameraDevice;
@property (nonatomic, weak) id<UINavigationControllerDelegate, UIImagePickerControllerDelegate> delegate;
@property (nonatomic) UIImagePickerControllerSourceType sourceType;
@property (nonatomic, copy) NSArray<NSString *> *mediaTypes;
@property (nonatomic) BOOL allowsEditing;
@property (nonatomic) UIImagePickerControllerCameraDevice cameraDevice;
@end
#endif
