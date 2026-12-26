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
- (CGFloat)contentScaleFactor { return UIScreen.mainScreen.scale; }
- (CGPoint)pointForMapPoint:(MKMapPoint)mapPoint {
  MKMapPoint o = _overlay.boundingMapRect.origin;
  return CGPointMake(mapPoint.x - o.x, mapPoint.y - o.y);
}
- (MKMapPoint)mapPointForPoint:(CGPoint)point {
  MKMapPoint o = _overlay.boundingMapRect.origin;
  return (MKMapPoint){point.x + o.x, point.y + o.y};
}
- (CGRect)rectForMapRect:(MKMapRect)mapRect {
  MKMapPoint o = _overlay.boundingMapRect.origin;
  return CGRectMake(mapRect.origin.x - o.x, mapRect.origin.y - o.y, mapRect.size.width, mapRect.size.height);
}
- (MKMapRect)mapRectForRect:(CGRect)rect {
  MKMapPoint o = _overlay.boundingMapRect.origin;
  return (MKMapRect){{rect.origin.x + o.x, rect.origin.y + o.y}, {rect.size.width, rect.size.height}};
}
- (BOOL)canDrawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale { return YES; }
- (void)drawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale inContext:(CGContextRef)context {}
- (void)setNeedsDisplay {
  UIView *ground = __apxGround;
  if (!ground) return;
  if (NSThread.isMainThread) [ground setNeedsDisplay];
  else ApxOnMain(^{ [ground setNeedsDisplay]; });
}
- (void)setNeedsDisplayInMapRect:(MKMapRect)mapRect { [self setNeedsDisplay]; }
- (void)setNeedsDisplayInMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale { [self setNeedsDisplay]; }
- (void)apxDraw:(CGContextRef)context place:(CGPoint (^)(MKMapPoint))place { (void)context; (void)place; }
- (void)_apxDrawInContext:(CGContextRef)context mapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale
                   origin:(MKMapPoint)origin turn:(double)turn scale:(double)scale {
  if (![self canDrawMapRect:mapRect zoomScale:zoomScale]) return;
  MKMapPoint o = _overlay.boundingMapRect.origin;
  CGContextSaveGState(context);
  CGContextSetAlpha(context, _alpha);
  CGContextTranslateCTM(context, (o.x + turn - origin.x) / scale, (o.y - origin.y) / scale);
  CGContextScaleCTM(context, 1.0 / scale, 1.0 / scale);
  [self drawMapRect:mapRect zoomScale:zoomScale inContext:context];
  CGContextRestoreGState(context);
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

// ---- Map tiles ----
@implementation MKTileOverlay
- (instancetype)initWithURLTemplate:(NSString *)URLTemplate {
  if ((self = [super init])) {
    _URLTemplate = [URLTemplate copy];
    _tileSize = CGSizeMake(256, 256);
    _minimumZ = 0;
    _maximumZ = 21;
  }
  return self;
}
- (CLLocationCoordinate2D)coordinate { return CLLocationCoordinate2DMake(0, 0); }
- (MKMapRect)boundingMapRect { return MKMapRectWorld; }
- (BOOL)intersectsMapRect:(MKMapRect)mapRect { return MKMapRectIntersectsRect(MKMapRectWorld, mapRect); }
- (NSURL *)URLForTilePath:(MKTileOverlayPath)path {
  if (!_URLTemplate.length) return [NSURL URLWithString:@"about:blank"];
  NSMutableString *s = [_URLTemplate mutableCopy];
  [s replaceOccurrencesOfString:@"{x}" withString:@(path.x).stringValue options:0 range:NSMakeRange(0, s.length)];
  [s replaceOccurrencesOfString:@"{y}" withString:@(path.y).stringValue options:0 range:NSMakeRange(0, s.length)];
  [s replaceOccurrencesOfString:@"{z}" withString:@(path.z).stringValue options:0 range:NSMakeRange(0, s.length)];
  NSInteger sc = path.contentScaleFactor >= 1.5 ? (NSInteger)llround(path.contentScaleFactor) : 1;
  [s replaceOccurrencesOfString:@"{scale}" withString:@(sc).stringValue options:0 range:NSMakeRange(0, s.length)];
  return [NSURL URLWithString:s] ?: [NSURL URLWithString:@"about:blank"];
}
- (void)loadTileAtPath:(MKTileOverlayPath)path result:(void (^)(NSData *, NSError *))result {
  if (!result) return;
  NSURL *url = [self URLForTilePath:path];
  if (!url || [url.absoluteString isEqual:@"about:blank"]) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      result(nil, [NSError errorWithDomain:MKErrorDomain code:MKErrorUnknown userInfo:nil]);
    });
    return;
  }
  if (url.isFileURL) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      NSError *err = nil;
      NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&err];
      result(data, err);
    });
    return;
  }
  NSURLSessionDataTask *task =
      [NSURLSession.sharedSession dataTaskWithURL:url
                                completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                                  if (error) { result(nil, error); return; }
                                  NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class]
                                                                ? (NSHTTPURLResponse *)response : nil;
                                  if (http && (http.statusCode < 200 || http.statusCode >= 300)) {
                                    result(nil, [NSError errorWithDomain:MKErrorDomain code:MKErrorServerFailure
                                                                userInfo:@{@"status" : @(http.statusCode)}]);
                                    return;
                                  }
                                  result(data, nil);
                                }];
  [task resume];
}
@end

@implementation MKTileOverlayRenderer {
  NSCache<NSString *, id> *_cache;
  NSMutableSet<NSString *> *_pending;
  NSUInteger _gen;
}
- (instancetype)initWithTileOverlay:(MKTileOverlay *)overlay {
  if ((self = [super initWithOverlay:overlay])) {
    _cache = [NSCache new];
    _cache.countLimit = 128;
    _pending = [NSMutableSet set];
  }
  return self;
}
- (void)reloadData {
  @synchronized(self) {
    _gen++;
    [_cache removeAllObjects];
    [_pending removeAllObjects];
  }
  [self setNeedsDisplay];
}
- (void)drawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale inContext:(CGContextRef)context {
  MKTileOverlay *tile = (MKTileOverlay *)self.overlay;
  if (![tile isKindOfClass:MKTileOverlay.class] || !isfinite(zoomScale) || zoomScale <= 0) return;
  double tileW = tile.tileSize.width > 0 ? tile.tileSize.width : 256.0;
  NSInteger minZ = MAX((NSInteger)0, tile.minimumZ), maxZ = MIN((NSInteger)21, MAX(minZ, tile.maximumZ));
  double rawZ = log2(zoomScale * MKMapSizeWorld.width / tileW);
  NSInteger z = isfinite(rawZ) ? MAX(minZ, MIN(maxZ, (NSInteger)llround(rawZ))) : minZ;
  NSInteger count = (NSInteger)1 << z;
  double span = MKMapSizeWorld.width / (double)count;
  if (span <= 0) return;
  NSInteger x0 = (NSInteger)floor(mapRect.origin.x / span);
  NSInteger x1 = (NSInteger)floor((mapRect.origin.x + mapRect.size.width - 1e-6) / span);
  NSInteger y0 = MAX((NSInteger)0, (NSInteger)floor(mapRect.origin.y / span));
  NSInteger y1 = MIN(count - 1, (NSInteger)floor((mapRect.origin.y + mapRect.size.height - 1e-6) / span));
  if (x1 < x0 || y1 < y0 || (x1 - x0 + 1) * (y1 - y0 + 1) > 64) return;
  CGFloat scale = self.contentScaleFactor;
  UIGraphicsPushContext(context);
  for (NSInteger ty = y0; ty <= y1; ty++) {
    NSInteger py = tile.geometryFlipped ? (count - 1 - ty) : ty;
    for (NSInteger tx = x0; tx <= x1; tx++) {
      NSInteger wx = ((tx % count) + count) % count;
      NSString *key = [NSString stringWithFormat:@"%ld/%ld/%ld@%.0f", (long)z, (long)wx, (long)py, scale];
      id cached = nil;
      BOOL start = NO;
      NSUInteger gen = 0;
      @synchronized(self) {
        cached = [_cache objectForKey:key];
        if (!cached && ![_pending containsObject:key]) {
          [_pending addObject:key];
          start = YES;
          gen = _gen;
        }
      }
      if ([cached isKindOfClass:UIImage.class]) {
        CGRect r = [self rectForMapRect:MKMapRectMake(tx * span, ty * span, span, span)];
        [(UIImage *)cached drawInRect:r];
      } else if (start) {
        MKTileOverlayPath path = {wx, py, z, scale};
        __weak MKTileOverlayRenderer *weak = self;
        [tile loadTileAtPath:path result:^(NSData *data, NSError *error) {
          MKTileOverlayRenderer *s = weak;
          if (!s) return;
          UIImage *img = !error && data.length ? [UIImage imageWithData:data] : nil;
          BOOL changed = NO;
          @synchronized(s) {
            if (s->_gen == gen) {
              [s->_pending removeObject:key];
              [s->_cache setObject:img ?: (id)NSNull.null forKey:key];
              changed = img != nil;
            }
          }
          if (changed) [s setNeedsDisplay];
        }];
      }
    }
  }
  UIGraphicsPopContext();
}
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
