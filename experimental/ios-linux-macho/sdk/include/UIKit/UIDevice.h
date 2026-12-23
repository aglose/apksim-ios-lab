#ifndef APX_UIDEVICE_H
#define APX_UIDEVICE_H
#import <Foundation/Foundation.h>
#import <UIKit/UIInterface.h>
#import <UIKit/UIKitDefines.h>
#import <UIKit/UIOrientation.h>
typedef NS_ENUM(NSInteger, UIDeviceBatteryState) {
  UIDeviceBatteryStateUnknown, UIDeviceBatteryStateUnplugged, UIDeviceBatteryStateCharging, UIDeviceBatteryStateFull
};
@interface UIDevice : NSObject
@property(class, nonatomic, readonly) UIDevice *currentDevice;
@property(nonatomic, readonly, strong) NSString *name;
@property(nonatomic, readonly, strong) NSString *model;
@property(nonatomic, readonly, strong) NSString *localizedModel;
@property(nonatomic, readonly, strong) NSString *systemName;
@property(nonatomic, readonly, strong) NSString *systemVersion;
@property(nonatomic, readonly) UIDeviceOrientation orientation;
@property(nonatomic, readonly, strong) NSUUID *identifierForVendor;
@property(nonatomic, readonly, getter=isGeneratingDeviceOrientationNotifications)
    BOOL generatesDeviceOrientationNotifications;
- (void)beginGeneratingDeviceOrientationNotifications;
- (void)endGeneratingDeviceOrientationNotifications;
@property(nonatomic, getter=isBatteryMonitoringEnabled) BOOL batteryMonitoringEnabled;
@property(nonatomic, readonly) UIDeviceBatteryState batteryState;
@property(nonatomic, readonly) float batteryLevel;
@property(nonatomic, getter=isProximityMonitoringEnabled) BOOL proximityMonitoringEnabled;
@property(nonatomic, readonly) BOOL proximityState;
@property(nonatomic, readonly, getter=isMultitaskingSupported) BOOL multitaskingSupported;
@property(nonatomic, readonly) UIUserInterfaceIdiom userInterfaceIdiom;
- (void)playInputClick;
@end
// An input view that answers YES may click: -[UIDevice playInputClick].
@protocol UIInputViewAudioFeedback <NSObject>
@optional
@property(nonatomic, readonly) BOOL enableInputClicksWhenVisible;
@end
static inline UIUserInterfaceIdiom UI_USER_INTERFACE_IDIOM(void) { return UIDevice.currentDevice.userInterfaceIdiom; }
UIKIT_EXTERN NSNotificationName const UIDeviceOrientationDidChangeNotification,
    UIDeviceBatteryStateDidChangeNotification, UIDeviceBatteryLevelDidChangeNotification,
    UIDeviceProximityStateDidChangeNotification;
#endif
