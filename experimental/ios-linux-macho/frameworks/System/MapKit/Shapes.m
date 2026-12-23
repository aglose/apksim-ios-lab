#import "MapKit_Private.h"

@implementation MKShape
- (CLLocationCoordinate2D)coordinate { return kCLLocationCoordinate2DInvalid; }
@end
@implementation MKPointAnnotation
@synthesize coordinate = _coordinate;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c {
  return [self initWithCoordinate:c title:nil subtitle:nil];
}
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c title:(NSString *)title subtitle:(NSString *)subtitle {
  if ((self = [super init])) {
    _coordinate = c;
    self.title = title;
    self.subtitle = subtitle;
  }
  return self;
}
@end
@implementation MKMultiPoint {
  NSMutableData *_points;
}
+ (instancetype)apxPoints:(const MKMapPoint *)points count:(NSUInteger)count {
  MKMultiPoint *m = [self new];
  m->_points = [NSMutableData dataWithBytes:points length:count * sizeof *points];
  return m;
}
+ (instancetype)apxCoordinates:(const CLLocationCoordinate2D *)coordinates count:(NSUInteger)count {
  MKMultiPoint *m = [self new];
  m->_points = [NSMutableData dataWithLength:count * sizeof(MKMapPoint)];
  MKMapPoint *p = m->_points.mutableBytes;
  for (NSUInteger i = 0; i < count; i++) p[i] = MKMapPointForCoordinate(coordinates[i]);
  return m;
}
- (MKMapPoint *)points { return _points.mutableBytes; }
- (NSUInteger)pointCount { return _points.length / sizeof(MKMapPoint); }
- (void)getCoordinates:(CLLocationCoordinate2D *)coordinates range:(NSRange)range {
  if (NSMaxRange(range) > self.pointCount)
    [NSException raise:NSRangeException format:@"range %@ is out of bounds", NSStringFromRange(range)];
  const MKMapPoint *p = _points.bytes;
  for (NSUInteger i = 0; i < range.length; i++) coordinates[i] = MKCoordinateForMapPoint(p[range.location + i]);
}
- (MKMapRect)boundingMapRect {
  const MKMapPoint *p = _points.bytes;
  MKMapRect r = MKMapRectNull;
  for (NSUInteger i = 0, n = self.pointCount; i < n; i++) r = MKMapRectUnion(r, (MKMapRect){p[i], {0, 0}});
  return r;
}
- (CLLocationCoordinate2D)coordinate {
  return self.pointCount ? MKCoordinateForMapPoint(apx_middle([self boundingMapRect])) : kCLLocationCoordinate2DInvalid;
}
@end
@implementation MKPolyline
@dynamic coordinate, boundingMapRect;
+ (instancetype)polylineWithPoints:(const MKMapPoint *)points count:(NSUInteger)count {
  return [self apxPoints:points count:count];
}
+ (instancetype)polylineWithCoordinates:(const CLLocationCoordinate2D *)c count:(NSUInteger)count {
  return [self apxCoordinates:c count:count];
}
@end
@implementation MKPolygon
@dynamic coordinate, boundingMapRect;
+ (instancetype)polygonWithPoints:(const MKMapPoint *)points count:(NSUInteger)count {
  return [self apxPoints:points count:count];
}
+ (instancetype)polygonWithCoordinates:(const CLLocationCoordinate2D *)c count:(NSUInteger)count {
  return [self apxCoordinates:c count:count];
}
@end
@implementation MKCircle
@synthesize coordinate = _coordinate;
+ (instancetype)circleWithCenterCoordinate:(CLLocationCoordinate2D)c radius:(CLLocationDistance)radius {
  MKCircle *circle = [self new];
  circle->_coordinate = c;
  circle->_radius = radius;
  return circle;
}
- (MKMapRect)boundingMapRect {
  double r = _radius * MKMapPointsPerMeterAtLatitude(_coordinate.latitude);
  MKMapPoint p = MKMapPointForCoordinate(_coordinate);
  return (MKMapRect){{p.x - r, p.y - r}, {2 * r, 2 * r}};
}
@end
@implementation MKUserLocation
- (CLLocationCoordinate2D)coordinate { return _location ? _location.coordinate : kCLLocationCoordinate2DInvalid; }
- (NSString *)title { return _title ?: @"My Location"; }
@end

@implementation MKOverlayRenderer
- (instancetype)initWithOverlay:(id<MKOverlay>)overlay {
  if ((self = [super init])) {
    _overlay = overlay;
    _alpha = 1;
  }
  return self;
}
- (void)apxDraw:(CGContextRef)context place:(CGPoint (^)(MKMapPoint))place {
  apx_gap("MapKit: overlay renderers that draw themselves (the overlay is not shown)");
}
@end
@implementation MKOverlayPathRenderer
- (void)apxDraw:(CGContextRef)context place:(CGPoint (^)(MKMapPoint))place {
  id<MKOverlay> o = self.overlay;
  UIBezierPath *path = [UIBezierPath bezierPath];
  if ([o isKindOfClass:[MKCircle class]]) {
    MKMapRect r = o.boundingMapRect;
    CGPoint a = place(r.origin), b = place((MKMapPoint){r.origin.x + r.size.width, r.origin.y + r.size.height});
    path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(a.x, a.y, b.x - a.x, b.y - a.y)];
  } else if ([o isKindOfClass:[MKMultiPoint class]]) {
    MKMultiPoint *m = (MKMultiPoint *)o;
    const MKMapPoint *p = m.points;
    for (NSUInteger i = 0, n = m.pointCount; i < n; i++) {
      if (i) [path addLineToPoint:place(p[i])];
      else [path moveToPoint:place(p[i])];
    }
    if ([o isKindOfClass:[MKPolygon class]] && m.pointCount) [path closePath];
  }
  if (_fillColor && ![o isKindOfClass:[MKPolyline class]]) {
    [_fillColor setFill];
    [path fillWithBlendMode:kCGBlendModeNormal alpha:self.alpha];
  }
  if (!_strokeColor) return;
  CGFloat dash[16];
  NSInteger n = 0;
  for (NSNumber *one in _lineDashPattern)
    if (n < 16) dash[n++] = one.doubleValue;
  if (n) [path setLineDash:dash count:n phase:0];
  path.lineWidth = _lineWidth > 0 ? _lineWidth : 1;
  path.lineJoinStyle = kCGLineJoinRound;
  path.lineCapStyle = n ? kCGLineCapButt : kCGLineCapRound;
  [_strokeColor setStroke];
  [path strokeWithBlendMode:kCGBlendModeNormal alpha:self.alpha];
}
@end
@implementation MKPolylineRenderer
- (instancetype)initWithPolyline:(MKPolyline *)polyline { return [self initWithOverlay:polyline]; }
@end
@implementation MKPolygonRenderer
- (instancetype)initWithPolygon:(MKPolygon *)polygon { return [self initWithOverlay:polygon]; }
@end
@implementation MKCircleRenderer
- (instancetype)initWithCircle:(MKCircle *)circle { return [self initWithOverlay:circle]; }
@end

// ---- Places ----
NSErrorDomain const MKErrorDomain = @"MKErrorDomain";
NSString *const MKLaunchOptionsDirectionsModeKey = @"MKLaunchOptionsDirectionsMode",
                *const MKLaunchOptionsMapTypeKey = @"MKLaunchOptionsMapType",
                *const MKLaunchOptionsMapCenterKey = @"MKLaunchOptionsMapCenter",
                *const MKLaunchOptionsMapSpanKey = @"MKLaunchOptionsMapSpan",
                *const MKLaunchOptionsDirectionsModeDriving = @"MKLaunchOptionsDirectionsModeDriving",
                *const MKLaunchOptionsDirectionsModeWalking = @"MKLaunchOptionsDirectionsModeWalking",
                *const MKLaunchOptionsDirectionsModeDefault = @"MKLaunchOptionsDirectionsModeDefault";
NSString *const MKLaunchOptionsCameraKey = @"MKLaunchOptionsCameraKey",
                *const MKLaunchOptionsShowsTrafficKey = @"MKLaunchOptionsShowsTrafficKey",
                *const MKLaunchOptionsDirectionsModeTransit = @"MKLaunchOptionsDirectionsModeTransit";
NSString *const MKMapItemTypeIdentifier = @"com.apple.mapkit.map-item",
                *const MKMapViewDefaultClusterAnnotationViewReuseIdentifier =
                    @"MKMapViewDefaultClusterAnnotationViewReuseIdentifier";
NSString *const MKAnnotationCalloutInfoDidChangeNotification = @"MKAnnotationCalloutInfoDidChangeNotification";
#define POI(name) MKPointOfInterestCategory const MKPointOfInterestCategory##name = @"MKPOICategory" #name;
POI(Airport) POI(AmusementPark) POI(Aquarium) POI(ATM) POI(Bakery) POI(Bank) POI(Beach) POI(Brewery) POI(Cafe)
POI(Campground) POI(CarRental) POI(EVCharger) POI(FireStation) POI(FitnessCenter) POI(FoodMarket) POI(GasStation)
POI(Hospital) POI(Hotel) POI(Laundry) POI(Library) POI(Marina) POI(MovieTheater) POI(Museum) POI(NationalPark)
POI(Nightlife) POI(Park) POI(Parking) POI(Pharmacy) POI(Police) POI(PostOffice) POI(PublicTransport) POI(Restaurant)
POI(Restroom) POI(School) POI(Stadium) POI(Store) POI(Theater) POI(University) POI(Winery) POI(Zoo)
@implementation MKPlacemark {
  CLLocationCoordinate2D _coordinate;
}
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c {
  return [self initWithCoordinate:c addressDictionary:nil];
}
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c addressDictionary:(NSDictionary *)address {
  if ((self = [super init])) {
    _coordinate = c;
    [self setValue:[[CLLocation alloc] initWithLatitude:c.latitude longitude:c.longitude] forKey:@"location"];
  }
  return self;
}
- (instancetype)initWithPlacemark:(CLPlacemark *)p {
  if ((self = [super initWithPlacemark:p]))
    _coordinate = p.location ? p.location.coordinate : kCLLocationCoordinate2DInvalid;
  return self;
}
- (CLLocationCoordinate2D)coordinate { return _coordinate; }
- (NSString *)title { return self.name; }
@end
@implementation MKMapItem
- (instancetype)initWithPlacemark:(MKPlacemark *)placemark {
  if ((self = [super init])) {
    _placemark = placemark;
    _name = [placemark.name copy];
  }
  return self;
}
+ (MKMapItem *)mapItemForCurrentLocation {
  MKMapItem *m = [self new];
  m->_isCurrentLocation = YES;
  m.name = @"Current Location";
  return m;
}
- (BOOL)openInMapsWithLaunchOptions:(NSDictionary *)options {
  return [MKMapItem openMapsWithItems:@[ self ] launchOptions:options];
}
+ (BOOL)openMapsWithItems:(NSArray *)items launchOptions:(NSDictionary *)options {
  apx_gap("MKMapItem: opening Maps (there is no such app here)");
  return NO;
}
@end
@implementation MKLocalSearchRequest
- (instancetype)initWithNaturalLanguageQuery:(NSString *)query {
  if ((self = [super init])) _naturalLanguageQuery = [query copy];
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  MKLocalSearchRequest *r = [[MKLocalSearchRequest alloc] initWithNaturalLanguageQuery:_naturalLanguageQuery ?: @""];
  r.region = _region;
  return r;
}
@end
@implementation MKLocalSearchResponse
@end
@implementation MKLocalSearch {
  id _answer;
}
- (instancetype)initWithRequest:(MKLocalSearchRequest *)request { return [super init]; }
- (BOOL)isSearching { return _answer != nil; }
- (void)startWithCompletionHandler:(void (^)(MKLocalSearchResponse *, NSError *))completion {
  apx_gap("MKLocalSearch (it fails: there is no search service here)");
  _answer = ApxAfter(0.1, ^{
    self->_answer = nil;
    completion(nil, [NSError errorWithDomain:MKErrorDomain code:MKErrorServerFailure userInfo:nil]);
  });
}
- (void)cancel {
  if (_answer) ApxCancel(_answer);
  _answer = nil;
}
@end
