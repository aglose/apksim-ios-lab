// Where the phone is: --location "LAT,LON" or the command `location LAT LON [ALTITUDE]`, and `location none` for a
// phone that cannot tell. A manager that updates gets the place at once and again when a command moves the phone.
#import <CoreLocation/CoreLocation.h>
#import "ApxSystem_Private.h"
#include "UIKitCore_Private.h"

static NSString *const kService = @"location";  // answers: 1 while the app is used, 2 always, 3 this time only
static NSHashTable<CLLocationManager *> *gManagers;
static BOOL gOnce;       // allowed until the app ends
static BOOL gAskedMore;  // the question about "always" comes once

static CLLocation *place(void) {
  const char *p = apx_param("location");
  double latitude, longitude, altitude = 0;
  if (!p) return nil;
  NSString *text = [@(p) stringByReplacingOccurrencesOfString:@"," withString:@" "];
  if (sscanf(text.UTF8String, "%lf %lf %lf", &latitude, &longitude, &altitude) < 2) return nil;
  CLLocationCoordinate2D c = {latitude, longitude};
  if (!CLLocationCoordinate2DIsValid(c)) return nil;
  return [[CLLocation alloc] initWithCoordinate:c altitude:altitude horizontalAccuracy:5 verticalAccuracy:-1
                                      timestamp:[NSDate date]];
}
static CLAuthorizationStatus authorization(void) {
  switch (ApxPermission(kService)) {
    case -1: return kCLAuthorizationStatusDenied;
    case 1: case 3: return kCLAuthorizationStatusAuthorizedWhenInUse;
    case 2: return kCLAuthorizationStatusAuthorizedAlways;
    default: return gOnce ? kCLAuthorizationStatusAuthorizedWhenInUse : kCLAuthorizationStatusNotDetermined;
  }
}
static BOOL allowed(void) { return authorization() >= kCLAuthorizationStatusAuthorizedAlways; }
static NSError *failure(CLError code) { return [NSError errorWithDomain:kCLErrorDomain code:code userInfo:nil]; }

@implementation CLLocationManager {
  BOOL _updating, _significant, _once, _told;
  CLAuthorizationStatus _lastStatus;
  CLLocation *_last;
}
+ (void)_apxChanged:(BOOL)moved {
  for (CLLocationManager *m in gManagers.allObjects) {
    [m _apxTellAuthorization];
    if (moved) [m _apxDeliver:NO];
  }
}
- (instancetype)init {
  if ((self = [super init])) {
    _distanceFilter = kCLDistanceFilterNone;
    _desiredAccuracy = kCLLocationAccuracyBest;
    _pausesLocationUpdatesAutomatically = YES;
    _activityType = CLActivityTypeOther;
    _headingFilter = 1;
    _headingOrientation = CLDeviceOrientationPortrait;
    _lastStatus = authorization();
    @synchronized([CLLocationManager class]) {
      if (!gManagers) {
        gManagers = [NSHashTable weakObjectsHashTable];
        ApxParameterObserve(@"location", ^{ [CLLocationManager _apxChanged:YES]; });
        ApxParameterObserve(@"permissions", ^{ [CLLocationManager _apxChanged:NO]; });
      }
      [gManagers addObject:self];
    }
  }
  return self;
}
- (void)setDelegate:(id<CLLocationManagerDelegate>)delegate {
  _delegate = delegate;
  if (_told || !delegate) return;
  // Every manager tells its delegate once how things stand.
  _told = YES;
  __weak CLLocationManager *weak = self;
  ApxOnMain(^{ [weak _apxSendAuthorization]; });
}
- (void)_apxSendAuthorization {
  _lastStatus = authorization();
  id<CLLocationManagerDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(locationManagerDidChangeAuthorization:)])
    [d locationManagerDidChangeAuthorization:self];
  else if ([d respondsToSelector:@selector(locationManager:didChangeAuthorizationStatus:)])
    [d locationManager:self didChangeAuthorizationStatus:_lastStatus];
}
- (void)_apxTellAuthorization {
  CLAuthorizationStatus before = _lastStatus;
  if (authorization() == before) return;
  [self _apxSendAuthorization];
  if (before != kCLAuthorizationStatusAuthorizedWhenInUse && before != kCLAuthorizationStatusAuthorizedAlways)
    [self _apxDeliver:YES];
  else if (!allowed()) [self _apxDeliver:YES];
}

// ---- Permission ----
+ (CLAuthorizationStatus)authorizationStatus { return authorization(); }
- (CLAuthorizationStatus)authorizationStatus { return authorization(); }
- (CLAccuracyAuthorization)accuracyAuthorization { return CLAccuracyAuthorizationFullAccuracy; }
- (BOOL)isAuthorizedForWidgetUpdates { return NO; }
- (NSString *)_apxUsage:(NSArray<NSString *> *)keys {
  for (NSString *key in keys) {
    if (ApxUsage(key).length) continue;
    // Unlike other services, this one only says so and does nothing.
    apx_log(
        [NSString
            stringWithFormat:@"This app has attempted to access privacy-sensitive data without a usage description. "
                             @"The app's Info.plist must contain an “%@” key with a string value explaining to the "
                             @"user how the app uses this "
                             @"data",
                             key]
            .UTF8String);
    return nil;
  }
  return ApxUsage(keys[0]);
}
- (void)_apxAskWithMessage:(NSString *)message {
  ApxPermissionAsk(kService, nil, [NSString stringWithFormat:@"Allow “%@” to use your location?", ApxAppName()],
                   message, @[ @"Allow Once", @"Allow While Using App", @"Don’t Allow" ], @[ @3, @1, @-1 ],
                   ^(NSInteger answer) {
                     if (answer == 3) {
                       gOnce = YES;
                       ApxPermissionSet(kService, 0);  // the next launch asks again
                     }
                     [CLLocationManager _apxChanged:NO];
                   });
}
- (void)requestWhenInUseAuthorization {
  if (authorization() != kCLAuthorizationStatusNotDetermined) return;
  NSString *text = [self _apxUsage:@[ @"NSLocationWhenInUseUsageDescription" ]];
  if (text) [self _apxAskWithMessage:text];
}
- (void)requestAlwaysAuthorization {
  CLAuthorizationStatus now = authorization();
  if (now != kCLAuthorizationStatusNotDetermined && now != kCLAuthorizationStatusAuthorizedWhenInUse) return;
  NSString *text =
      [self _apxUsage:@[ @"NSLocationAlwaysAndWhenInUseUsageDescription", @"NSLocationWhenInUseUsageDescription" ]];
  if (!text) return;
  if (now == kCLAuthorizationStatusNotDetermined) {
    [self _apxAskWithMessage:text];
  } else if (!gOnce && !gAskedMore) {
    gAskedMore = YES;
    ApxSystemAlert(
        [NSString stringWithFormat:@"Allow “%@” to also use your location even when you are not using the app?",
                                   ApxAppName()],
        text, @[ @"Keep Only While Using", @"Change to Always Allow" ], ^(NSInteger index) {
          if (index == 1) ApxPermissionSet(kService, 2);
          [CLLocationManager _apxChanged:NO];
        });
  }
}
- (void)requestTemporaryFullAccuracyAuthorizationWithPurposeKey:(NSString *)key
                                                     completion:(void (^)(NSError *))completion {
  if (completion) ApxOnMain(^{ completion(nil); });
}

// ---- Places ----
+ (BOOL)locationServicesEnabled { return YES; }
- (CLLocation *)location { return allowed() ? place() : nil; }
- (void)_apxDeliver:(BOOL)first {  // on the main thread
  if (!_updating && !_once && !_significant) return;
  if (authorization() == kCLAuthorizationStatusNotDetermined) return;  // waits for the answer
  if (ApxAppState() == UIApplicationStateBackground && !_allowsBackgroundLocationUpdates && !_significant) return;
  id<CLLocationManagerDelegate> d = _delegate;
  CLLocation *here = allowed() ? place() : nil;
  if (!here) {
    _once = NO;
    if ([d respondsToSelector:@selector(locationManager:didFailWithError:)])
      [d locationManager:self didFailWithError:failure(allowed() ? kCLErrorLocationUnknown : kCLErrorDenied)];
    return;
  }
  if (!first && !_once && _last && _distanceFilter > 0 && [here distanceFromLocation:_last] < _distanceFilter) return;
  CLLocation *before = _last;
  _once = NO;
  _last = here;
  if ([d respondsToSelector:@selector(locationManager:didUpdateLocations:)])
    [d locationManager:self didUpdateLocations:@[ here ]];
  else if ([d respondsToSelector:@selector(locationManager:didUpdateToLocation:fromLocation:)])
    [d locationManager:self didUpdateToLocation:here fromLocation:before];
}
- (void)_apxDeliverSoon {
  __weak CLLocationManager *weak = self;
  ApxOnMain(^{ [weak _apxDeliver:YES]; });
}
- (void)startUpdatingLocation {
  if (_updating) return;
  _updating = YES;
  [self _apxDeliverSoon];
}
- (void)stopUpdatingLocation { _updating = _once = NO; }
- (void)requestLocation {
  if (![_delegate respondsToSelector:@selector(locationManager:didUpdateLocations:)])
    [NSException raise:NSInternalInconsistencyException
                format:@"Delegate must respond to locationManager:didUpdateLocations:"];
  if (![_delegate respondsToSelector:@selector(locationManager:didFailWithError:)])
    [NSException raise:NSInternalInconsistencyException
                format:@"Delegate must respond to locationManager:didFailWithError:"];
  if (_once) return;
  _once = YES;
  [self _apxDeliverSoon];
}
- (void)setAllowsBackgroundLocationUpdates:(BOOL)allows {
  if (allows && ![[[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIBackgroundModes"] containsObject:@"location"])
    [NSException raise:NSInternalInconsistencyException format:@"Invalid parameter not satisfying: !stayUp || "
     @"CLClientIsBackgroundable(internal->fClient) || _CFMZEnabled()"];
  _allowsBackgroundLocationUpdates = allows;
}
+ (BOOL)significantLocationChangeMonitoringAvailable { return YES; }
- (void)startMonitoringSignificantLocationChanges {
  _significant = YES;
  [self _apxDeliverSoon];
}
- (void)stopMonitoringSignificantLocationChanges { _significant = NO; }

// ---- What this phone does not have: a compass, beacons, regions that wake the app ----
+ (BOOL)headingAvailable { return NO; }
- (CLHeading *)heading { return nil; }
- (void)startUpdatingHeading { apx_gap("CLLocationManager: the compass (headingAvailable is NO)"); }
- (void)stopUpdatingHeading {}
- (void)dismissHeadingCalibrationDisplay {}
+ (BOOL)isRangingAvailable { return NO; }
+ (BOOL)deferredLocationUpdatesAvailable { return NO; }
+ (BOOL)isMonitoringAvailableForClass:(Class)regionClass { return NO; }
- (CLLocationDistance)maximumRegionMonitoringDistance { return -1; }
- (NSSet<CLRegion *> *)monitoredRegions { return [NSSet set]; }
- (void)startMonitoringForRegion:(CLRegion *)region {
  apx_gap("CLLocationManager: region monitoring (isMonitoringAvailableForClass: is NO)");
  ApxOnMain(^{
    if ([self.delegate respondsToSelector:@selector(locationManager:monitoringDidFailForRegion:withError:)])
      [self.delegate locationManager:self monitoringDidFailForRegion:region
                           withError:failure(kCLErrorRegionMonitoringFailure)];
  });
}
- (void)stopMonitoringForRegion:(CLRegion *)region {}
- (void)requestStateForRegion:(CLRegion *)region {
  ApxOnMain(^{
    CLRegionState state = CLRegionStateUnknown;
    CLLocation *here = self.location;
    if (here && [region isKindOfClass:[CLCircularRegion class]])
      state =
          [(CLCircularRegion *)region containsCoordinate:here.coordinate] ? CLRegionStateInside : CLRegionStateOutside;
    if ([self.delegate respondsToSelector:@selector(locationManager:didDetermineState:forRegion:)])
      [self.delegate locationManager:self didDetermineState:state forRegion:region];
  });
}
@end

@implementation CLGeocoder {
  BOOL _cancelled;
}
- (void)_apxFail:(CLGeocodeCompletionHandler)done {
  apx_gap("CLGeocoder (there is no geocoding service: every request ends with kCLErrorNetwork)");
  _geocoding = YES;
  _cancelled = NO;
  ApxOnMain(^{
    self->_geocoding = NO;
    if (done) done(nil, failure(self->_cancelled ? kCLErrorGeocodeCanceled : kCLErrorNetwork));
  });
}
- (void)cancelGeocode { _cancelled = YES; }
- (void)reverseGeocodeLocation:(CLLocation *)l completionHandler:(CLGeocodeCompletionHandler)done { [self _apxFail:done]; }
- (void)reverseGeocodeLocation:(CLLocation *)l
               preferredLocale:(NSLocale *)locale
             completionHandler:(CLGeocodeCompletionHandler)done {
  [self _apxFail:done];
}
- (void)geocodeAddressDictionary:(NSDictionary *)address completionHandler:(CLGeocodeCompletionHandler)done {
  [self _apxFail:done];
}
- (void)geocodeAddressString:(NSString *)address completionHandler:(CLGeocodeCompletionHandler)done {
  [self _apxFail:done];
}
- (void)geocodeAddressString:(NSString *)address
                    inRegion:(CLRegion *)region
           completionHandler:(CLGeocodeCompletionHandler)done {
  [self _apxFail:done];
}
- (void)geocodeAddressString:(NSString *)address
                    inRegion:(CLRegion *)region
             preferredLocale:(NSLocale *)locale
           completionHandler:(CLGeocodeCompletionHandler)done {
  [self _apxFail:done];
}
@end
