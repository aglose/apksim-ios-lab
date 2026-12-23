#ifndef APX_COREMOTION_H
#define APX_COREMOTION_H
#import <Foundation/Foundation.h>
// No sensors: everything that can be asked for is not available, and updates never come.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const CMErrorDomain;
typedef enum {
  CMErrorNULL = 100,
  CMErrorDeviceRequiresMovement,
  CMErrorTrueNorthNotAvailable,
  CMErrorUnknown,
  CMErrorMotionActivityNotAvailable,
  CMErrorMotionActivityNotAuthorized,
  CMErrorMotionActivityNotEntitled,
  CMErrorInvalidParameter,
  CMErrorInvalidAction,
  CMErrorNotAvailable,
  CMErrorNotEntitled,
  CMErrorNotAuthorized,
} CMError;
typedef NS_ENUM(NSInteger, CMAuthorizationStatus) {
  CMAuthorizationStatusNotDetermined = 0,
  CMAuthorizationStatusRestricted,
  CMAuthorizationStatusDenied,
  CMAuthorizationStatusAuthorized,
};
typedef struct { double x, y, z; } CMAcceleration;
typedef struct { double x, y, z; } CMRotationRate;
typedef struct { double x, y, z; } CMMagneticField;
typedef struct { double x, y, z, w; } CMQuaternion;
typedef NS_OPTIONS(NSUInteger, CMAttitudeReferenceFrame) {
  CMAttitudeReferenceFrameXArbitraryZVertical = 1 << 0,
  CMAttitudeReferenceFrameXArbitraryCorrectedZVertical = 1 << 1,
  CMAttitudeReferenceFrameXMagneticNorthZVertical = 1 << 2,
  CMAttitudeReferenceFrameXTrueNorthZVertical = 1 << 3,
};
@interface CMLogItem : NSObject
@property (nonatomic, readonly) NSTimeInterval timestamp;
@end
@interface CMAccelerometerData : CMLogItem
@property (nonatomic, readonly) CMAcceleration acceleration;
@end
@interface CMGyroData : CMLogItem
@property (nonatomic, readonly) CMRotationRate rotationRate;
@end
@interface CMMagnetometerData : CMLogItem
@property (nonatomic, readonly) CMMagneticField magneticField;
@end
@interface CMAttitude : NSObject
@property (nonatomic, readonly) double roll, pitch, yaw;
@property (nonatomic, readonly) CMQuaternion quaternion;
@end
@interface CMDeviceMotion : CMLogItem
@property (nonatomic, readonly) CMAttitude *attitude;
@property (nonatomic, readonly) CMRotationRate rotationRate;
@property (nonatomic, readonly) CMAcceleration gravity, userAcceleration;
@property (nonatomic, readonly) double heading;
@end
typedef void (^CMAccelerometerHandler)(CMAccelerometerData *_Nullable data, NSError *_Nullable error);
typedef void (^CMGyroHandler)(CMGyroData *_Nullable data, NSError *_Nullable error);
typedef void (^CMMagnetometerHandler)(CMMagnetometerData *_Nullable data, NSError *_Nullable error);
typedef void (^CMDeviceMotionHandler)(CMDeviceMotion *_Nullable motion, NSError *_Nullable error);
@interface CMMotionManager : NSObject
@property (nonatomic) NSTimeInterval accelerometerUpdateInterval, gyroUpdateInterval, magnetometerUpdateInterval,
    deviceMotionUpdateInterval;
@property (nonatomic, readonly, getter=isAccelerometerAvailable) BOOL accelerometerAvailable;
@property (nonatomic, readonly, getter=isAccelerometerActive) BOOL accelerometerActive;
@property (nonatomic, readonly, getter=isGyroAvailable) BOOL gyroAvailable;
@property (nonatomic, readonly, getter=isGyroActive) BOOL gyroActive;
@property (nonatomic, readonly, getter=isMagnetometerAvailable) BOOL magnetometerAvailable;
@property (nonatomic, readonly, getter=isMagnetometerActive) BOOL magnetometerActive;
@property (nonatomic, readonly, getter=isDeviceMotionAvailable) BOOL deviceMotionAvailable;
@property (nonatomic, readonly, getter=isDeviceMotionActive) BOOL deviceMotionActive;
@property (readonly, nullable) CMAccelerometerData *accelerometerData;
@property (readonly, nullable) CMGyroData *gyroData;
@property (readonly, nullable) CMMagnetometerData *magnetometerData;
@property (readonly, nullable) CMDeviceMotion *deviceMotion;
@property (nonatomic) BOOL showsDeviceMovementDisplay;
+ (CMAttitudeReferenceFrame)availableAttitudeReferenceFrames;
- (void)startAccelerometerUpdates;
- (void)startAccelerometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMAccelerometerHandler)handler;
- (void)stopAccelerometerUpdates;
- (void)startGyroUpdates;
- (void)startGyroUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMGyroHandler)handler;
- (void)stopGyroUpdates;
- (void)startMagnetometerUpdates;
- (void)startMagnetometerUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMMagnetometerHandler)handler;
- (void)stopMagnetometerUpdates;
- (void)startDeviceMotionUpdates;
- (void)startDeviceMotionUpdatesToQueue:(NSOperationQueue *)queue withHandler:(CMDeviceMotionHandler)handler;
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)referenceFrame;
- (void)startDeviceMotionUpdatesUsingReferenceFrame:(CMAttitudeReferenceFrame)referenceFrame
                                            toQueue:(NSOperationQueue *)queue
                                        withHandler:(CMDeviceMotionHandler)handler;
- (void)stopDeviceMotionUpdates;
@end
@interface CMPedometerData : NSObject
@property (nonatomic, readonly) NSDate *startDate;
@property (nonatomic, readonly) NSDate *endDate;
@property (nonatomic, readonly) NSNumber *numberOfSteps;
@property (nonatomic, readonly, nullable) NSNumber *distance;
@property (nonatomic, readonly, nullable) NSNumber *floorsAscended;
@property (nonatomic, readonly, nullable) NSNumber *floorsDescended;
@end
typedef void (^CMPedometerHandler)(CMPedometerData *_Nullable pedometerData, NSError *_Nullable error);
@interface CMPedometer : NSObject
+ (BOOL)isStepCountingAvailable;
+ (BOOL)isDistanceAvailable;
+ (BOOL)isFloorCountingAvailable;
+ (BOOL)isPaceAvailable;
+ (BOOL)isCadenceAvailable;
+ (CMAuthorizationStatus)authorizationStatus;
- (void)queryPedometerDataFromDate:(NSDate *)start toDate:(NSDate *)end withHandler:(CMPedometerHandler)handler;
- (void)startPedometerUpdatesFromDate:(NSDate *)start withHandler:(CMPedometerHandler)handler;
- (void)stopPedometerUpdates;
@end
@interface CMMotionActivity : CMLogItem
@property (nonatomic, readonly) NSDate *startDate;
@property (nonatomic, readonly) BOOL unknown, stationary, walking, running, automotive, cycling;
@end
@interface CMMotionActivityManager : NSObject
+ (BOOL)isActivityAvailable;
+ (CMAuthorizationStatus)authorizationStatus;
- (void)queryActivityStartingFromDate:(NSDate *)start
                               toDate:(NSDate *)end
                              toQueue:(NSOperationQueue *)queue
                          withHandler:(void (^)(NSArray<CMMotionActivity *> *_Nullable, NSError *_Nullable))handler;
- (void)startActivityUpdatesToQueue:(NSOperationQueue *)queue
                        withHandler:(void (^)(CMMotionActivity *_Nullable))handler;
- (void)stopActivityUpdates;
@end
@interface CMAltitudeData : CMLogItem
@property (nonatomic, readonly) NSNumber *relativeAltitude;
@property (nonatomic, readonly) NSNumber *pressure;
@end
@interface CMAltimeter : NSObject
+ (BOOL)isRelativeAltitudeAvailable;
+ (CMAuthorizationStatus)authorizationStatus;
- (void)startRelativeAltitudeUpdatesToQueue:(NSOperationQueue *)queue
                                withHandler:(void (^)(CMAltitudeData *_Nullable, NSError *_Nullable))handler;
- (void)stopRelativeAltitudeUpdates;
@end
NS_ASSUME_NONNULL_END
#endif
