// Map points: a Mercator square of 2^28 points a side, x to the east from 180°W and y to the south.
#import "MapKit_Private.h"

#define WORLD 268435456.0
#define EARTH 6378137.0
const MKMapSize MKMapSizeWorld = {WORLD, WORLD};
const MKMapRect MKMapRectWorld = {{0, 0}, {WORLD, WORLD}}, MKMapRectNull = {{INFINITY, INFINITY}, {0, 0}};

MKMapPoint MKMapPointForCoordinate(CLLocationCoordinate2D c) {
  if (!CLLocationCoordinate2DIsValid(c)) return (MKMapPoint){-1, -1};
  double s = sin(c.latitude * M_PI / 180), y = 0.5 - log((1 + s) / (1 - s)) / (4 * M_PI);
  return (MKMapPoint){(c.longitude + 180) / 360 * WORLD, MIN(1, MAX(0, y)) * WORLD};
}
CLLocationCoordinate2D MKCoordinateForMapPoint(MKMapPoint p) {
  double y = (0.5 - p.y / WORLD) * 2 * M_PI, x = p.x / WORLD;
  if (x < 0 || x > 1) x -= floor(x);  // a rectangle may go on across 180°: once around is the same place
  return CLLocationCoordinate2DMake(90 - 360 * atan(exp(-y)) / M_PI, x * 360 - 180);
}
CLLocationDistance MKMetersPerMapPointAtLatitude(CLLocationDegrees latitude) {
  return 2 * M_PI * EARTH * cos(latitude * M_PI / 180) / WORLD;
}
double MKMapPointsPerMeterAtLatitude(CLLocationDegrees latitude) { return 1 / MKMetersPerMapPointAtLatitude(latitude); }
CLLocationDistance MKMetersBetweenMapPoints(MKMapPoint a, MKMapPoint b) {
  CLLocationCoordinate2D p = MKCoordinateForMapPoint(a), q = MKCoordinateForMapPoint(b);
  CLLocation *from = [[CLLocation alloc] initWithLatitude:p.latitude longitude:p.longitude];
  return [from distanceFromLocation:[[CLLocation alloc] initWithLatitude:q.latitude longitude:q.longitude]];
}
// The lengths of a degree on WGS 84.
MKCoordinateRegion MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2D center, CLLocationDistance high,
                                                      CLLocationDistance wide) {
  double f = center.latitude * M_PI / 180;
  double north = 111132.954 - 559.822 * cos(2 * f) + 1.175 * cos(4 * f), east = 111412.84 * cos(f) - 93.5 * cos(3 * f);
  return MKCoordinateRegionMake(center, MKCoordinateSpanMake(high / north, east > 0 ? MIN(360, wide / east) : 360));
}
MKCoordinateRegion MKCoordinateRegionForMapRect(MKMapRect r) {
  CLLocationCoordinate2D a = MKCoordinateForMapPoint(r.origin);
  CLLocationCoordinate2D b =
      MKCoordinateForMapPoint((MKMapPoint){r.origin.x + r.size.width, r.origin.y + r.size.height});
  CLLocationCoordinate2D middle = MKCoordinateForMapPoint(apx_middle(r));
  return MKCoordinateRegionMake(middle, MKCoordinateSpanMake(a.latitude - b.latitude, r.size.width / WORLD * 360));
}
MKMapRect apx_rect_of_region(MKCoordinateRegion region) {
  double lat = region.center.latitude, up = region.span.latitudeDelta / 2, side = region.span.longitudeDelta / 2;
  MKMapPoint a = MKMapPointForCoordinate(CLLocationCoordinate2DMake(MIN(90, lat + up), region.center.longitude));
  MKMapPoint b = MKMapPointForCoordinate(CLLocationCoordinate2DMake(MAX(-90, lat - up), region.center.longitude));
  double half = side / 360 * WORLD;  // y ends near 85°, for a, b and what is beyond them alike
  return (MKMapRect){{a.x - half, a.y}, {2 * half, b.y - a.y}};
}
BOOL MKMapRectIsNull(MKMapRect r) { return isinf(r.origin.x) || isinf(r.origin.y); }
BOOL MKMapRectIsEmpty(MKMapRect r) { return MKMapRectIsNull(r) || r.size.width == 0 || r.size.height == 0; }
MKMapRect MKMapRectUnion(MKMapRect a, MKMapRect b) {
  if (MKMapRectIsNull(a)) return b;
  if (MKMapRectIsNull(b)) return a;
  double x = MIN(a.origin.x, b.origin.x), y = MIN(a.origin.y, b.origin.y);
  double right = MAX(a.origin.x + a.size.width, b.origin.x + b.size.width);
  return (MKMapRect){{x, y}, {right - x, MAX(a.origin.y + a.size.height, b.origin.y + b.size.height) - y}};
}
MKMapRect MKMapRectInset(MKMapRect r, double dx, double dy) {
  if (MKMapRectIsNull(r) || r.size.width < 2 * dx || r.size.height < 2 * dy) return MKMapRectNull;
  return (MKMapRect){{r.origin.x + dx, r.origin.y + dy}, {r.size.width - 2 * dx, r.size.height - 2 * dy}};
}
BOOL MKMapRectContainsPoint(MKMapRect r, MKMapPoint p) {
  return p.x >= r.origin.x && p.y >= r.origin.y && p.x < r.origin.x + r.size.width && p.y < r.origin.y + r.size.height;
}
BOOL MKMapRectIntersectsRect(MKMapRect a, MKMapRect b) {
  return !MKMapRectIsNull(a) && !MKMapRectIsNull(b) && a.origin.x < b.origin.x + b.size.width &&
         b.origin.x < a.origin.x + a.size.width && a.origin.y < b.origin.y + b.size.height &&
         b.origin.y < a.origin.y + a.size.height;
}
@implementation NSValue (NSValueMapKitGeometryExtensions)
+ (NSValue *)valueWithMKCoordinate:(CLLocationCoordinate2D)c {
  return [self valueWithBytes:&c objCType:@encode(CLLocationCoordinate2D)];
}
+ (NSValue *)valueWithMKCoordinateSpan:(MKCoordinateSpan)s {
  return [self valueWithBytes:&s objCType:@encode(MKCoordinateSpan)];
}
- (CLLocationCoordinate2D)MKCoordinateValue {
  CLLocationCoordinate2D c;
  [self getValue:&c size:sizeof c];
  return c;
}
- (MKCoordinateSpan)MKCoordinateSpanValue {
  MKCoordinateSpan s;
  [self getValue:&s size:sizeof s];
  return s;
}
@end
