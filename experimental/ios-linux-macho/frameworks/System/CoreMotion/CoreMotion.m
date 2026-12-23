#import <CoreMotion/CoreMotion.h>
#include "apx.h"

NSErrorDomain const CMErrorDomain = @"CMErrorDomain";
static void gap(void) { apx_gap("CoreMotion (this phone has no sensors: nothing is available and no updates come)"); }
static NSError *missing(void) { return [NSError errorWithDomain:CMErrorDomain code:CMErrorNotAvailable userInfo:nil]; }

@implementation CMLogItem
@end
@implementation CMAccelerometerData
@end
@implementation CMGyroData
@end
@implementation CMMagnetometerData
@end
@implementation CMAttitude
@end
@implementation CMDeviceMotion
@end
@implementation CMPedometerData
@end
@implementation CMMotionActivity
@end
@implementation CMAltitudeData
@end
@implementation CMMotionManager
+ (CMAttitudeReferenceFrame)availableAttitudeReferenceFrames { return 0; }
- (void)startAccelerometerUpdates { gap(); }
- (void)startAccelerometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMAccelerometerHandler)handler {
  gap();
}
- (void)stopAccelerometerUpdates {}
- (void)startGyroUpdates { gap(); }
- (void)startGyroUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMGyroHandler)handler { gap(); }
- (void)stopGyroUpdates {}
- (void)startMagnetometerUpdates { gap(); }
- (void)startMagnetometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMMagnetometerHandler)handler { gap(); }
- (void)stopMagnetometerUpdates {}
- (void)startDeviceMotionUpdates { gap(); }
- (void)startDeviceMotionUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMDeviceMotionHandler)handler { gap(); }
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)frame { gap(); }
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)frame
                                            toQueue:(NSOperationQueue *)queue
                                        withHandler:(CMDeviceMotionHandler)handler {
  gap();
}
- (void)stopDeviceMotionUpdates {}
@end
@implementation CMPedometer
+ (BOOL)isStepCountingAvailable { return NO; }
+ (BOOL)isDistanceAvailable { return NO; }
+ (BOOL)isFloorCountingAvailable { return NO; }
+ (BOOL)isPaceAvailable { return NO; }
+ (BOOL)isCadenceAvailable { return NO; }
+ (CMAuthorizationStatus)authorizationStatus { return CMAuthorizationStatusNotDetermined; }
- (void)queryPedometerDataFromDate:(NSDate *)start toDate:(NSDate *)end withHandler:(CMPedometerHandler)handler {
  gap();
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ handler(nil, missing()); });
}
- (void)startPedometerUpdatesFromDate:(NSDate *)start withHandler:(CMPedometerHandler)handler {
  [self queryPedometerDataFromDate:start toDate:start withHandler:handler];
}
- (void)stopPedometerUpdates {}
@end
@implementation CMMotionActivityManager
+ (BOOL)isActivityAvailable { return NO; }
+ (CMAuthorizationStatus)authorizationStatus { return CMAuthorizationStatusNotDetermined; }
- (void)queryActivityStartingFromDate:(NSDate *)start
                               toDate:(NSDate *)end
                              toQueue:(NSOperationQueue *)queue
                          withHandler:(void (^)(NSArray<CMMotionActivity *> *, NSError *))handler {
  gap();
  [queue addOperationWithBlock:^{ handler(nil, missing()); }];
}
- (void)startActivityUpdatesToQueue:(NSOperationQueue *)queue withHandler:(void (^)(CMMotionActivity *))handler {
  gap();
}
- (void)stopActivityUpdates {}
@end
@implementation CMAltimeter
+ (BOOL)isRelativeAltitudeAvailable { return NO; }
+ (CMAuthorizationStatus)authorizationStatus { return CMAuthorizationStatusNotDetermined; }
- (void)startRelativeAltitudeUpdatesToQueue:(NSOperationQueue *)queue
                                withHandler:(void (^)(CMAltitudeData *, NSError *))handler {
  gap();
  [queue addOperationWithBlock:^{ handler(nil, missing()); }];
}
- (void)stopRelativeAltitudeUpdates {}
@end
