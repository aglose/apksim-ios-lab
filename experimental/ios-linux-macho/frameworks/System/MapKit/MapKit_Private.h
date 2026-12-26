#import <MapKit/MapKit.h>
#import "ApxSystem_Private.h"
#include <math.h>

static inline MKMapPoint apx_middle(MKMapRect r) {
  return (MKMapPoint){r.origin.x + r.size.width / 2, r.origin.y + r.size.height / 2};
}
MKMapRect apx_rect_of_region(MKCoordinateRegion region);

@interface MKUserLocation ()
@property (nonatomic, readwrite, getter=isUpdating) BOOL updating;
@property (readwrite, nonatomic) CLLocation *location;
@end
@interface MKAnnotationView ()
@property (nonatomic, readwrite) UIView *apxCallout;
@end
@interface MKOverlayRenderer ()
@property (nonatomic, weak) UIView *_apxGround;
// The path of the overlay with `place` giving the position of a map point in the view.
- (void)apxDraw:(CGContextRef)context place:(CGPoint (^)(MKMapPoint))place;
- (void)_apxDrawInContext:(CGContextRef)context mapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale
                   origin:(MKMapPoint)origin turn:(double)turn scale:(double)scale;
@end
