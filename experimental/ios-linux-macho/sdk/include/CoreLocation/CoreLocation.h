#ifndef APX_CORELOCATION_H
#define APX_CORELOCATION_H
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// ---- Values ----
typedef double CLLocationDegrees;
typedef double CLLocationAccuracy;
typedef double CLLocationSpeed;
typedef double CLLocationSpeedAccuracy;
typedef double CLLocationDirection;
typedef double CLLocationDirectionAccuracy;
typedef double CLLocationDistance;
typedef double CLHeadingComponentValue;
typedef struct CLLocationCoordinate2D {
  CLLocationDegrees latitude, longitude;
} CLLocationCoordinate2D;
FOUNDATION_EXPORT const CLLocationDistance kCLDistanceFilterNone, CLLocationDistanceMax;
FOUNDATION_EXPORT const NSTimeInterval CLTimeIntervalMax;
FOUNDATION_EXPORT const CLLocationDegrees kCLHeadingFilterNone;
FOUNDATION_EXPORT const CLLocationAccuracy kCLLocationAccuracyBestForNavigation, kCLLocationAccuracyBest,
    kCLLocationAccuracyNearestTenMeters, kCLLocationAccuracyHundredMeters, kCLLocationAccuracyKilometer,
    kCLLocationAccuracyThreeKilometers, kCLLocationAccuracyReduced;
FOUNDATION_EXPORT const CLLocationCoordinate2D kCLLocationCoordinate2DInvalid;
FOUNDATION_EXPORT BOOL CLLocationCoordinate2DIsValid(CLLocationCoordinate2D coord);
FOUNDATION_EXPORT CLLocationCoordinate2D CLLocationCoordinate2DMake(CLLocationDegrees latitude,
                                                                    CLLocationDegrees longitude);

// ---- Errors ----
FOUNDATION_EXPORT NSErrorDomain const kCLErrorDomain, CLLocationPushServiceErrorDomain;
FOUNDATION_EXPORT NSString *const kCLErrorUserInfoAlternateRegionKey;
typedef NS_ENUM(NSInteger, CLError) {
  kCLErrorLocationUnknown = 0,
  kCLErrorDenied,
  kCLErrorNetwork,
  kCLErrorHeadingFailure,
  kCLErrorRegionMonitoringDenied,
  kCLErrorRegionMonitoringFailure,
  kCLErrorRegionMonitoringSetupDelayed,
  kCLErrorRegionMonitoringResponseDelayed,
  kCLErrorGeocodeFoundNoResult,
  kCLErrorGeocodeFoundPartialResult,
  kCLErrorGeocodeCanceled,
  kCLErrorDeferredFailed,
  kCLErrorDeferredNotUpdatingLocation,
  kCLErrorDeferredAccuracyTooLow,
  kCLErrorDeferredDistanceFiltered,
  kCLErrorDeferredCanceled,
  kCLErrorRangingUnavailable,
  kCLErrorRangingFailure,
  kCLErrorPromptDeclined,
};

// ---- Places ----
@interface CLFloor : NSObject <NSCopying, NSSecureCoding>
@property (nonatomic, readonly) NSInteger level;
@end
@interface CLLocation : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithLatitude:(CLLocationDegrees)latitude longitude:(CLLocationDegrees)longitude;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(CLLocationDistance)altitude
                horizontalAccuracy:(CLLocationAccuracy)hAccuracy
                  verticalAccuracy:(CLLocationAccuracy)vAccuracy
                         timestamp:(NSDate *)timestamp;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(CLLocationDistance)altitude
                horizontalAccuracy:(CLLocationAccuracy)hAccuracy
                  verticalAccuracy:(CLLocationAccuracy)vAccuracy
                            course:(CLLocationDirection)course
                             speed:(CLLocationSpeed)speed
                         timestamp:(NSDate *)timestamp;
@property (nonatomic, readonly) CLLocationCoordinate2D coordinate;
@property (nonatomic, readonly) CLLocationDistance altitude;
@property (nonatomic, readonly) CLLocationDistance ellipsoidalAltitude;
@property (nonatomic, readonly) CLLocationAccuracy horizontalAccuracy;
@property (nonatomic, readonly) CLLocationAccuracy verticalAccuracy;
@property (nonatomic, readonly) CLLocationDirection course;
@property (nonatomic, readonly) CLLocationDirectionAccuracy courseAccuracy;
@property (nonatomic, readonly) CLLocationSpeed speed;
@property (nonatomic, readonly) CLLocationSpeedAccuracy speedAccuracy;
@property (nonatomic, readonly, copy) NSDate *timestamp;
@property (nonatomic, readonly, copy, nullable) CLFloor *floor;
- (CLLocationDistance)distanceFromLocation:(const CLLocation *)location;
@end
@interface CLHeading : NSObject <NSCopying, NSSecureCoding>
@property (nonatomic, readonly) CLLocationDirection magneticHeading;
@property (nonatomic, readonly) CLLocationDirection trueHeading;
@property (nonatomic, readonly) CLLocationDirection headingAccuracy;
@property (nonatomic, readonly) CLHeadingComponentValue x, y, z;
@property (nonatomic, readonly, copy) NSDate *timestamp;
@end
typedef NS_ENUM(NSInteger, CLRegionState) { CLRegionStateUnknown, CLRegionStateInside, CLRegionStateOutside };
// What Swift's CLMonitor.Event.State stands for.
typedef NS_ENUM(NSUInteger, CLMonitoringState) {
  CLMonitoringStateUnknown = 0,
  CLMonitoringStateSatisfied,
  CLMonitoringStateUnsatisfied,
  CLMonitoringStateUnmonitored
} NS_REFINED_FOR_SWIFT;
@interface CLRegion : NSObject <NSCopying, NSSecureCoding>
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic) BOOL notifyOnEntry;
@property (nonatomic) BOOL notifyOnExit;
@end
@interface CLCircularRegion : CLRegion
- (instancetype)initWithCenter:(CLLocationCoordinate2D)center
                        radius:(CLLocationDistance)radius
                    identifier:(NSString *)identifier;
@property (nonatomic, readonly) CLLocationCoordinate2D center;
@property (nonatomic, readonly) CLLocationDistance radius;
- (BOOL)containsCoordinate:(CLLocationCoordinate2D)coordinate;
@end
@interface CLPlacemark : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithPlacemark:(CLPlacemark *)placemark;
@property (nonatomic, readonly, copy, nullable) CLLocation *location;
@property (nonatomic, readonly, copy, nullable) CLRegion *region;
@property (nonatomic, readonly, copy, nullable) NSTimeZone *timeZone;
@property (nonatomic, readonly, copy, nullable) NSString *name, *thoroughfare, *subThoroughfare, *locality,
    *subLocality, *administrativeArea, *subAdministrativeArea, *postalCode, *ISOcountryCode, *country, *inlandWater,
    *ocean;
@property (nonatomic, readonly, copy, nullable) NSArray<NSString *> *areasOfInterest;
@end
typedef void (^CLGeocodeCompletionHandler)(NSArray<CLPlacemark *> *_Nullable placemarks, NSError *_Nullable error);
@interface CLGeocoder : NSObject  // answers kCLErrorNetwork: there is no geocoding service here
@property (nonatomic, readonly, getter=isGeocoding) BOOL geocoding;
- (void)reverseGeocodeLocation:(CLLocation *)location completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)reverseGeocodeLocation:(CLLocation *)location
               preferredLocale:(nullable NSLocale *)locale
             completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)geocodeAddressDictionary:(NSDictionary *)addressDictionary
               completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)geocodeAddressString:(NSString *)addressString completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)geocodeAddressString:(NSString *)addressString
                    inRegion:(nullable CLRegion *)region
           completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)geocodeAddressString:(NSString *)addressString
                    inRegion:(nullable CLRegion *)region
             preferredLocale:(nullable NSLocale *)locale
           completionHandler:(CLGeocodeCompletionHandler)completionHandler;
- (void)cancelGeocode;
@end

// ---- The manager ----
typedef NS_ENUM(int, CLAuthorizationStatus) {
  kCLAuthorizationStatusNotDetermined = 0,
  kCLAuthorizationStatusRestricted,
  kCLAuthorizationStatusDenied,
  kCLAuthorizationStatusAuthorizedAlways,
  kCLAuthorizationStatusAuthorizedWhenInUse,
  kCLAuthorizationStatusAuthorized = kCLAuthorizationStatusAuthorizedAlways,
};
typedef NS_ENUM(NSInteger, CLAccuracyAuthorization) {
  CLAccuracyAuthorizationFullAccuracy,
  CLAccuracyAuthorizationReducedAccuracy
};
typedef NS_ENUM(NSInteger, CLActivityType) {
  CLActivityTypeOther = 1,
  CLActivityTypeAutomotiveNavigation,
  CLActivityTypeFitness,
  CLActivityTypeOtherNavigation,
  CLActivityTypeAirborne,
};
typedef NS_ENUM(int, CLDeviceOrientation) {
  CLDeviceOrientationUnknown = 0,
  CLDeviceOrientationPortrait,
  CLDeviceOrientationPortraitUpsideDown,
  CLDeviceOrientationLandscapeLeft,
  CLDeviceOrientationLandscapeRight,
  CLDeviceOrientationFaceUp,
  CLDeviceOrientationFaceDown,
};
@class CLLocationManager;
@protocol CLLocationManagerDelegate <NSObject>
@optional
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations;
- (void)locationManager:(CLLocationManager *)manager
    didUpdateToLocation:(CLLocation *)newLocation
           fromLocation:(CLLocation *)oldLocation;
- (void)locationManager:(CLLocationManager *)manager didUpdateHeading:(CLHeading *)newHeading;
- (BOOL)locationManagerShouldDisplayHeadingCalibration:(CLLocationManager *)manager;
- (void)locationManager:(CLLocationManager *)manager
      didDetermineState:(CLRegionState)state
              forRegion:(CLRegion *)region;
- (void)locationManager:(CLLocationManager *)manager didEnterRegion:(CLRegion *)region;
- (void)locationManager:(CLLocationManager *)manager didExitRegion:(CLRegion *)region;
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error;
- (void)locationManager:(CLLocationManager *)manager
    monitoringDidFailForRegion:(nullable CLRegion *)region
                     withError:(NSError *)error;
- (void)locationManager:(CLLocationManager *)manager didChangeAuthorizationStatus:(CLAuthorizationStatus)status;
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager;
- (void)locationManager:(CLLocationManager *)manager didStartMonitoringForRegion:(CLRegion *)region;
- (void)locationManagerDidPauseLocationUpdates:(CLLocationManager *)manager;
- (void)locationManagerDidResumeLocationUpdates:(CLLocationManager *)manager;
- (void)locationManager:(CLLocationManager *)manager didFinishDeferredUpdatesWithError:(nullable NSError *)error;
@end
@interface CLLocationManager : NSObject
+ (CLAuthorizationStatus)authorizationStatus;
@property (nonatomic, readonly) CLAuthorizationStatus authorizationStatus;
@property (nonatomic, readonly) CLAccuracyAuthorization accuracyAuthorization;
@property (nonatomic, readonly, getter=isAuthorizedForWidgetUpdates) BOOL authorizedForWidgetUpdates;
+ (BOOL)locationServicesEnabled;
+ (BOOL)headingAvailable;
+ (BOOL)significantLocationChangeMonitoringAvailable;
+ (BOOL)isMonitoringAvailableForClass:(Class)regionClass;
+ (BOOL)isRangingAvailable;
+ (BOOL)deferredLocationUpdatesAvailable;
@property (weak, nonatomic, nullable) id<CLLocationManagerDelegate> delegate;
@property (nonatomic) CLActivityType activityType;
@property (nonatomic) CLLocationDistance distanceFilter;
@property (nonatomic) CLLocationAccuracy desiredAccuracy;
@property (nonatomic) BOOL pausesLocationUpdatesAutomatically;
@property (nonatomic) BOOL allowsBackgroundLocationUpdates;
@property (nonatomic) BOOL showsBackgroundLocationIndicator;
@property (nonatomic, readonly, copy, nullable) CLLocation *location;
@property (nonatomic) CLLocationDegrees headingFilter;
@property (nonatomic) CLDeviceOrientation headingOrientation;
@property (nonatomic, readonly, copy, nullable) CLHeading *heading;
@property (nonatomic, readonly) CLLocationDistance maximumRegionMonitoringDistance;
@property (nonatomic, readonly, copy) NSSet<__kindof CLRegion *> *monitoredRegions;
- (void)requestWhenInUseAuthorization;
- (void)requestAlwaysAuthorization;
- (void)requestTemporaryFullAccuracyAuthorizationWithPurposeKey:(NSString *)purposeKey
                                                     completion:(void (^_Nullable)(NSError *_Nullable))completion;
- (void)startUpdatingLocation;
- (void)stopUpdatingLocation;
- (void)requestLocation;
- (void)startUpdatingHeading;
- (void)stopUpdatingHeading;
- (void)dismissHeadingCalibrationDisplay;
- (void)startMonitoringSignificantLocationChanges;
- (void)stopMonitoringSignificantLocationChanges;
- (void)startMonitoringForRegion:(CLRegion *)region;
- (void)stopMonitoringForRegion:(CLRegion *)region;
- (void)requestStateForRegion:(CLRegion *)region;
@end
NS_ASSUME_NONNULL_END
#endif
