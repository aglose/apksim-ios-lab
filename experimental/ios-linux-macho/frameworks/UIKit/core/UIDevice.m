#import "UIKitCore_Private.h"
#include <string.h>

NSNotificationName const UIDeviceOrientationDidChangeNotification = @"UIDeviceOrientationDidChangeNotification";
NSNotificationName const UIDeviceBatteryStateDidChangeNotification = @"UIDeviceBatteryStateDidChangeNotification";
NSNotificationName const UIDeviceBatteryLevelDidChangeNotification = @"UIDeviceBatteryLevelDidChangeNotification";
NSNotificationName const UIDeviceProximityStateDidChangeNotification = @"UIDeviceProximityStateDidChangeNotification";

@implementation UIDevice {
  int _orientationUsers;
  NSUUID *_vendor;
}
@synthesize batteryMonitoringEnabled = _battery, proximityMonitoringEnabled = _proximity;
+ (UIDevice *)currentDevice {
  static UIDevice *device;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ device = [UIDevice new]; });
  return device;
}
- (NSString *)model {
  return self.userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"iPad" : @"iPhone";
}
- (NSString *)name {
  return self.model;  // what apps without the entitlement get since iOS 16
}
- (NSString *)localizedModel {
  return self.model;
}
- (NSString *)systemName {
  return @"iOS";
}
- (NSString *)systemVersion {
  NSOperatingSystemVersion v = [NSProcessInfo processInfo].operatingSystemVersion;
  if (v.patchVersion) {
    return [NSString stringWithFormat:@"%ld.%ld.%ld", (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion];
  }
  return [NSString stringWithFormat:@"%ld.%ld", (long)v.majorVersion, (long)v.minorVersion];
}
- (UIDeviceOrientation)orientation {
  // Of the interface's orientations the sideways ones have the opposite name.
  switch (ApxOrientation) {
    case UIInterfaceOrientationLandscapeLeft: return UIDeviceOrientationLandscapeRight;
    case UIInterfaceOrientationLandscapeRight: return UIDeviceOrientationLandscapeLeft;
    case UIInterfaceOrientationPortraitUpsideDown: return UIDeviceOrientationPortraitUpsideDown;
    default: return UIDeviceOrientationPortrait;
  }
}
// Private on iOS too: apps turned themselves with [device setValue:... forKey:@"orientation"] until iOS 16, which does
// nothing any more but say so.
- (void)setOrientation:(UIDeviceOrientation)orientation {
  NSLog(@"BUG IN CLIENT OF UIKIT: Setting UIDevice.orientation is not supported. "
        @"Please use UIWindowScene.requestGeometryUpdate(_:)");
}
- (NSUUID *)identifierForVendor {
  if (_vendor) return _vendor;
  NSString *file = nil;
  const char *dir = apx_param("dataDir");
  if (dir) file = [[NSString stringWithUTF8String:dir] stringByAppendingPathComponent:@"Library/.vendor-id"];
  NSString *saved = file ? [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:NULL] : nil;
  _vendor = saved ? [[NSUUID alloc] initWithUUIDString:saved] : nil;
  if (!_vendor) {
    _vendor = [NSUUID UUID];
    if (file) [_vendor.UUIDString writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  }
  return _vendor;
}
- (BOOL)isGeneratingDeviceOrientationNotifications {
  return _orientationUsers > 0;
}
- (void)beginGeneratingDeviceOrientationNotifications {
  _orientationUsers++;
}
- (void)endGeneratingDeviceOrientationNotifications {
  if (_orientationUsers > 0) _orientationUsers--;
}
- (UIDeviceBatteryState)batteryState {
  return _battery ? UIDeviceBatteryStateUnplugged : UIDeviceBatteryStateUnknown;
}
- (float)batteryLevel {
  return _battery ? 1 : -1;
}
- (BOOL)proximityState {
  return NO;
}
- (BOOL)isMultitaskingSupported {
  return YES;
}
- (UIUserInterfaceIdiom)userInterfaceIdiom {
  return ApxMainTraits().userInterfaceIdiom;
}
- (void)playInputClick {
}
@end
