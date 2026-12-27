#ifndef APX_MAPKIT_H
#define APX_MAPKIT_H
#import <CoreLocation/CoreLocation.h>
#import <UIKit/UIKit.h>
// A map without map data: a grid of the region with its annotations and overlays, which pans and zooms. Searches and
// directions fail as without a network.
NS_ASSUME_NONNULL_BEGIN
// ---- Geometry ----
typedef struct { CLLocationDegrees latitudeDelta, longitudeDelta; } MKCoordinateSpan;
typedef struct {
  CLLocationCoordinate2D center;
  MKCoordinateSpan span;
} MKCoordinateRegion;
typedef struct { double x, y; } MKMapPoint;
typedef struct { double width, height; } MKMapSize;
typedef struct {
  MKMapPoint origin;
  MKMapSize size;
} MKMapRect;
FOUNDATION_EXPORT const MKMapSize MKMapSizeWorld NS_SWIFT_NAME(MKMapSize.world);
FOUNDATION_EXPORT const MKMapRect MKMapRectWorld NS_SWIFT_NAME(MKMapRect.world);
FOUNDATION_EXPORT const MKMapRect MKMapRectNull NS_SWIFT_NAME(MKMapRect.null);
NS_INLINE MKCoordinateSpan MKCoordinateSpanMake(CLLocationDegrees latitudeDelta, CLLocationDegrees longitudeDelta) {
  return (MKCoordinateSpan){latitudeDelta, longitudeDelta};
}
NS_INLINE MKCoordinateRegion MKCoordinateRegionMake(CLLocationCoordinate2D center, MKCoordinateSpan span) {
  return (MKCoordinateRegion){center, span};
}
FOUNDATION_EXPORT MKCoordinateRegion MKCoordinateRegionMakeWithDistance(CLLocationCoordinate2D center,
                                                                        CLLocationDistance latitudinalMeters,
                                                                        CLLocationDistance longitudinalMeters)
    NS_SWIFT_NAME(MKCoordinateRegion.init(center:latitudinalMeters:longitudinalMeters:));
FOUNDATION_EXPORT MKMapPoint MKMapPointForCoordinate(CLLocationCoordinate2D coordinate) NS_SWIFT_NAME(MKMapPoint.init(_:));
FOUNDATION_EXPORT CLLocationCoordinate2D MKCoordinateForMapPoint(MKMapPoint mapPoint) NS_SWIFT_NAME(getter:MKMapPoint.coordinate(self:));
FOUNDATION_EXPORT CLLocationDistance MKMetersPerMapPointAtLatitude(CLLocationDegrees latitude);
FOUNDATION_EXPORT double MKMapPointsPerMeterAtLatitude(CLLocationDegrees latitude);
FOUNDATION_EXPORT CLLocationDistance MKMetersBetweenMapPoints(MKMapPoint a, MKMapPoint b) NS_SWIFT_NAME(MKMapPoint.distance(self:to:));
FOUNDATION_EXPORT MKCoordinateRegion MKCoordinateRegionForMapRect(MKMapRect rect) NS_SWIFT_NAME(MKCoordinateRegion.init(_:));
NS_INLINE MKMapPoint MKMapPointMake(double x, double y) { return (MKMapPoint){x, y}; }
NS_INLINE MKMapSize MKMapSizeMake(double width, double height) { return (MKMapSize){width, height}; }
NS_INLINE MKMapRect MKMapRectMake(double x, double y, double width, double height) {
  return (MKMapRect){{x, y}, {width, height}};
}
FOUNDATION_EXPORT BOOL MKMapRectIsNull(MKMapRect rect) NS_SWIFT_NAME(getter:MKMapRect.isNull(self:));
FOUNDATION_EXPORT BOOL MKMapRectIsEmpty(MKMapRect rect) NS_SWIFT_NAME(getter:MKMapRect.isEmpty(self:));
FOUNDATION_EXPORT MKMapRect MKMapRectUnion(MKMapRect a, MKMapRect b) NS_SWIFT_NAME(MKMapRect.union(self:_:));
FOUNDATION_EXPORT MKMapRect MKMapRectInset(MKMapRect rect, double dx, double dy) NS_SWIFT_NAME(MKMapRect.insetBy(self:dx:dy:));
FOUNDATION_EXPORT BOOL MKMapRectContainsPoint(MKMapRect rect, MKMapPoint point) NS_SWIFT_NAME(MKMapRect.contains(self:_:));
FOUNDATION_EXPORT BOOL MKMapRectIntersectsRect(MKMapRect a, MKMapRect b) NS_SWIFT_NAME(MKMapRect.intersects(self:_:));
@interface NSValue (NSValueMapKitGeometryExtensions)
+ (NSValue *)valueWithMKCoordinate:(CLLocationCoordinate2D)coordinate;
+ (NSValue *)valueWithMKCoordinateSpan:(MKCoordinateSpan)span;
@property (readonly) CLLocationCoordinate2D MKCoordinateValue;
@property (readonly) MKCoordinateSpan MKCoordinateSpanValue;
@end

// ---- Annotations and overlays ----
@protocol MKAnnotation <NSObject>
@property (nonatomic, readonly) CLLocationCoordinate2D coordinate;
@optional
@property (nonatomic, readonly, copy, nullable) NSString *title;
@property (nonatomic, readonly, copy, nullable) NSString *subtitle;
- (void)setCoordinate:(CLLocationCoordinate2D)newCoordinate;
@end
@protocol MKOverlay <MKAnnotation>
@required
@property (nonatomic, readonly) CLLocationCoordinate2D coordinate;
@property (nonatomic, readonly) MKMapRect boundingMapRect;
@optional
- (BOOL)intersectsMapRect:(MKMapRect)mapRect;
- (BOOL)canReplaceMapContent;
@end
@interface MKShape : NSObject <MKAnnotation>
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@end
@interface MKPointAnnotation : MKShape
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                             title:(nullable NSString *)title
                          subtitle:(nullable NSString *)subtitle;
@property (nonatomic) CLLocationCoordinate2D coordinate;
@end
@interface MKMultiPoint : MKShape
- (MKMapPoint *)points NS_RETURNS_INNER_POINTER;
@property (nonatomic, readonly) NSUInteger pointCount;
- (void)getCoordinates:(CLLocationCoordinate2D *)coords range:(NSRange)range;
@end
@interface MKPolyline : MKMultiPoint <MKOverlay>
+ (instancetype)polylineWithPoints:(const MKMapPoint *)points count:(NSUInteger)count;
+ (instancetype)polylineWithCoordinates:(const CLLocationCoordinate2D *)coords count:(NSUInteger)count;
@end
@interface MKPolygon : MKMultiPoint <MKOverlay>
+ (instancetype)polygonWithPoints:(const MKMapPoint *)points count:(NSUInteger)count;
+ (instancetype)polygonWithCoordinates:(const CLLocationCoordinate2D *)coords count:(NSUInteger)count;
@end
@interface MKCircle : MKShape <MKOverlay>
+ (instancetype)circleWithCenterCoordinate:(CLLocationCoordinate2D)coord radius:(CLLocationDistance)radius;
@property (nonatomic, readonly) CLLocationCoordinate2D coordinate;
@property (nonatomic, readonly) CLLocationDistance radius;
@end
@interface MKUserLocation : NSObject <MKAnnotation>
@property (nonatomic, readonly, getter=isUpdating) BOOL updating;
@property (readonly, nonatomic, nullable) CLLocation *location;
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@end
typedef CGFloat MKZoomScale;
typedef struct {
  NSInteger x;
  NSInteger y;
  NSInteger z;
  CGFloat contentScaleFactor;
} MKTileOverlayPath;

@interface MKOverlayRenderer : NSObject
- (instancetype)initWithOverlay:(id<MKOverlay>)overlay;
@property (nonatomic, readonly) id<MKOverlay> overlay;
@property (nonatomic) CGFloat alpha;
@property (readonly) CGFloat contentScaleFactor;
- (CGPoint)pointForMapPoint:(MKMapPoint)mapPoint;
- (MKMapPoint)mapPointForPoint:(CGPoint)point;
- (CGRect)rectForMapRect:(MKMapRect)mapRect;
- (MKMapRect)mapRectForRect:(CGRect)rect;
- (BOOL)canDrawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale;
- (void)drawMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale inContext:(CGContextRef)context;
- (void)setNeedsDisplay;
- (void)setNeedsDisplayInMapRect:(MKMapRect)mapRect;
- (void)setNeedsDisplayInMapRect:(MKMapRect)mapRect zoomScale:(MKZoomScale)zoomScale;
@end
@interface MKOverlayPathRenderer : MKOverlayRenderer
@property (nonatomic, nullable) UIColor *fillColor;
@property (nonatomic, nullable) UIColor *strokeColor;
@property (nonatomic) CGFloat lineWidth;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *lineDashPattern;
@end
@interface MKPolylineRenderer : MKOverlayPathRenderer
- (instancetype)initWithPolyline:(MKPolyline *)polyline;
@end
@interface MKPolygonRenderer : MKOverlayPathRenderer
- (instancetype)initWithPolygon:(MKPolygon *)polygon;
@end
@interface MKCircleRenderer : MKOverlayPathRenderer
- (instancetype)initWithCircle:(MKCircle *)circle;
@end
@interface MKTileOverlay : NSObject <MKOverlay>
- (instancetype)initWithURLTemplate:(nullable NSString *)URLTemplate;
@property CGSize tileSize;
@property (getter=isGeometryFlipped) BOOL geometryFlipped;
@property NSInteger minimumZ;
@property NSInteger maximumZ;
@property (readonly, nullable) NSString *URLTemplate;
@property (nonatomic) BOOL canReplaceMapContent;
- (NSURL *)URLForTilePath:(MKTileOverlayPath)path;
- (void)loadTileAtPath:(MKTileOverlayPath)path result:(void (^)(NSData *_Nullable tileData, NSError *_Nullable error))result;
@end
@interface MKTileOverlayRenderer : MKOverlayRenderer
- (instancetype)initWithTileOverlay:(MKTileOverlay *)overlay;
- (void)reloadData;
@end

// ---- Views ----
FOUNDATION_EXPORT NSString *const MKMapViewDefaultAnnotationViewReuseIdentifier;
@interface MKAnnotationView : UIView
- (instancetype)initWithAnnotation:(nullable id<MKAnnotation>)annotation
                   reuseIdentifier:(nullable NSString *)reuseIdentifier;
@property (nonatomic, readonly, nullable) NSString *reuseIdentifier;
- (void)prepareForReuse;
- (void)prepareForDisplay;
@property (nonatomic, nullable) id<MKAnnotation> annotation;
@property (nonatomic, nullable) UIImage *image;
@property (nonatomic) CGPoint centerOffset;
@property (nonatomic) CGPoint calloutOffset;
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic, getter=isHighlighted) BOOL highlighted;
@property (nonatomic, getter=isSelected) BOOL selected;
- (void)setSelected:(BOOL)selected animated:(BOOL)animated;
@property (nonatomic) BOOL canShowCallout;
@property (nonatomic, nullable) UIView *leftCalloutAccessoryView;
@property (nonatomic, nullable) UIView *rightCalloutAccessoryView;
@property (nonatomic, nullable) UIView *detailCalloutAccessoryView;
@property (nonatomic, getter=isDraggable) BOOL draggable;
@property (nonatomic, copy, nullable) NSString *clusteringIdentifier;
@end
typedef NS_ENUM(NSUInteger, MKPinAnnotationColor) {
  MKPinAnnotationColorRed = 0,
  MKPinAnnotationColorGreen,
  MKPinAnnotationColorPurple,
};
@interface MKPinAnnotationView : MKAnnotationView
@property (nonatomic, null_resettable) UIColor *pinTintColor;
@property (nonatomic) MKPinAnnotationColor pinColor;
@property (nonatomic) BOOL animatesDrop;
@end
@interface MKMarkerAnnotationView : MKAnnotationView
@property (nonatomic, copy, nullable) UIColor *markerTintColor;
@property (nonatomic, copy, nullable) UIColor *glyphTintColor;
@property (nonatomic, copy, nullable) NSString *glyphText;
@property (nonatomic, copy, nullable) UIImage *glyphImage;
@end
typedef NS_ENUM(NSUInteger, MKMapType) {
  MKMapTypeStandard = 0,
  MKMapTypeSatellite,
  MKMapTypeHybrid,
  MKMapTypeSatelliteFlyover,
  MKMapTypeHybridFlyover,
  MKMapTypeMutedStandard,
};
typedef NS_ENUM(NSInteger, MKUserTrackingMode) {
  MKUserTrackingModeNone = 0,
  MKUserTrackingModeFollow,
  MKUserTrackingModeFollowWithHeading,
};
typedef NS_ENUM(NSInteger, MKOverlayLevel) { MKOverlayLevelAboveRoads = 0, MKOverlayLevelAboveLabels };
@class MKMapView;
@protocol MKMapViewDelegate <NSObject>
@optional
- (void)mapView:(MKMapView *)mapView regionWillChangeAnimated:(BOOL)animated;
- (void)mapView:(MKMapView *)mapView regionDidChangeAnimated:(BOOL)animated;
- (void)mapViewDidChangeVisibleRegion:(MKMapView *)mapView;
- (void)mapViewWillStartLoadingMap:(MKMapView *)mapView;
- (void)mapViewDidFinishLoadingMap:(MKMapView *)mapView;
- (void)mapViewDidFailLoadingMap:(MKMapView *)mapView withError:(NSError *)error;
- (void)mapViewWillStartRenderingMap:(MKMapView *)mapView;
- (void)mapViewDidFinishRenderingMap:(MKMapView *)mapView fullyRendered:(BOOL)fullyRendered;
- (nullable MKAnnotationView *)mapView:(MKMapView *)mapView viewForAnnotation:(id<MKAnnotation>)annotation;
- (void)mapView:(MKMapView *)mapView didAddAnnotationViews:(NSArray<MKAnnotationView *> *)views;
- (void)mapView:(MKMapView *)mapView
                   annotationView:(MKAnnotationView *)view
    calloutAccessoryControlTapped:(UIControl *)control;
- (void)mapView:(MKMapView *)mapView didSelectAnnotationView:(MKAnnotationView *)view;
- (void)mapView:(MKMapView *)mapView didDeselectAnnotationView:(MKAnnotationView *)view;
- (void)mapView:(MKMapView *)mapView didUpdateUserLocation:(MKUserLocation *)userLocation;
- (void)mapView:(MKMapView *)mapView didFailToLocateUserWithError:(NSError *)error;
- (MKOverlayRenderer *)mapView:(MKMapView *)mapView rendererForOverlay:(id<MKOverlay>)overlay;
@end
@interface MKMapView : UIView
@property (nonatomic, weak, nullable) id<MKMapViewDelegate> delegate;
@property (nonatomic) MKMapType mapType;
@property (nonatomic) MKCoordinateRegion region;
- (void)setRegion:(MKCoordinateRegion)region animated:(BOOL)animated;
@property (nonatomic) CLLocationCoordinate2D centerCoordinate;
- (void)setCenterCoordinate:(CLLocationCoordinate2D)coordinate animated:(BOOL)animated;
- (MKCoordinateRegion)regionThatFits:(MKCoordinateRegion)region;
@property (nonatomic) MKMapRect visibleMapRect;
- (void)setVisibleMapRect:(MKMapRect)mapRect animated:(BOOL)animate;
- (void)setVisibleMapRect:(MKMapRect)mapRect edgePadding:(UIEdgeInsets)insets animated:(BOOL)animate;
- (CGPoint)convertCoordinate:(CLLocationCoordinate2D)coordinate toPointToView:(nullable UIView *)view;
- (CLLocationCoordinate2D)convertPoint:(CGPoint)point toCoordinateFromView:(nullable UIView *)view;
@property (nonatomic, getter=isZoomEnabled) BOOL zoomEnabled;
@property (nonatomic, getter=isScrollEnabled) BOOL scrollEnabled;
@property (nonatomic, getter=isRotateEnabled) BOOL rotateEnabled;
@property (nonatomic, getter=isPitchEnabled) BOOL pitchEnabled;
@property (nonatomic) BOOL showsCompass;
@property (nonatomic) BOOL showsScale;
@property (nonatomic) BOOL showsTraffic;
@property (nonatomic) BOOL showsBuildings;
@property (nonatomic) BOOL showsUserLocation;
@property (nonatomic, readonly) MKUserLocation *userLocation;
@property (nonatomic) MKUserTrackingMode userTrackingMode;
- (void)setUserTrackingMode:(MKUserTrackingMode)mode animated:(BOOL)animated;
- (void)addAnnotation:(id<MKAnnotation>)annotation;
- (void)addAnnotations:(NSArray<id<MKAnnotation>> *)annotations;
- (void)removeAnnotation:(id<MKAnnotation>)annotation;
- (void)removeAnnotations:(NSArray<id<MKAnnotation>> *)annotations;
@property (nonatomic, readonly) NSArray<id<MKAnnotation>> *annotations;
- (nullable MKAnnotationView *)viewForAnnotation:(id<MKAnnotation>)annotation;
- (nullable MKAnnotationView *)dequeueReusableAnnotationViewWithIdentifier:(NSString *)identifier;
- (MKAnnotationView *)dequeueReusableAnnotationViewWithIdentifier:(NSString *)identifier
                                                    forAnnotation:(id<MKAnnotation>)annotation;
- (void)registerClass:(nullable Class)viewClass forAnnotationViewWithReuseIdentifier:(NSString *)identifier;
- (void)selectAnnotation:(id<MKAnnotation>)annotation animated:(BOOL)animated;
- (void)deselectAnnotation:(nullable id<MKAnnotation>)annotation animated:(BOOL)animated;
@property (nonatomic, copy) NSArray<id<MKAnnotation>> *selectedAnnotations;
- (void)showAnnotations:(NSArray<id<MKAnnotation>> *)annotations animated:(BOOL)animated;
- (void)addOverlay:(id<MKOverlay>)overlay NS_SWIFT_NAME(addOverlay(_:));
- (void)addOverlay:(id<MKOverlay>)overlay level:(MKOverlayLevel)level NS_SWIFT_NAME(addOverlay(_:level:));
- (void)addOverlays:(NSArray<id<MKOverlay>> *)overlays NS_SWIFT_NAME(addOverlays(_:));
- (void)removeOverlay:(id<MKOverlay>)overlay NS_SWIFT_NAME(removeOverlay(_:));
- (void)removeOverlays:(NSArray<id<MKOverlay>> *)overlays NS_SWIFT_NAME(removeOverlays(_:));
@property (nonatomic, readonly) NSArray<id<MKOverlay>> *overlays;
- (nullable MKOverlayRenderer *)rendererForOverlay:(id<MKOverlay>)overlay;
@end

// ---- Places and routes ----
FOUNDATION_EXPORT NSErrorDomain const MKErrorDomain;
typedef NS_ENUM(NSUInteger, MKErrorCode) {
  MKErrorUnknown = 1,
  MKErrorServerFailure,
  MKErrorLoadingThrottled,
  MKErrorPlacemarkNotFound,
  MKErrorDirectionsNotFound,
};
@interface MKPlacemark : CLPlacemark <MKAnnotation>
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                 addressDictionary:(nullable NSDictionary<NSString *, id> *)addressDictionary;
@end
FOUNDATION_EXPORT NSString *const MKLaunchOptionsDirectionsModeKey, *const MKLaunchOptionsMapTypeKey,
    *const MKLaunchOptionsMapCenterKey, *const MKLaunchOptionsMapSpanKey, *const MKLaunchOptionsDirectionsModeDriving,
    *const MKLaunchOptionsDirectionsModeWalking, *const MKLaunchOptionsDirectionsModeDefault;
FOUNDATION_EXPORT NSString *const MKLaunchOptionsCameraKey, *const MKLaunchOptionsShowsTrafficKey,
    *const MKLaunchOptionsDirectionsModeTransit;
FOUNDATION_EXPORT NSString *const MKMapItemTypeIdentifier, *const MKMapViewDefaultClusterAnnotationViewReuseIdentifier;
FOUNDATION_EXPORT NSNotificationName const MKAnnotationCalloutInfoDidChangeNotification;
typedef NSString *MKPointOfInterestCategory NS_TYPED_ENUM;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryAirport;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryAmusementPark;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryAquarium;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryATM NS_SWIFT_NAME(atm);
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryBakery;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryBank;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryBeach;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryBrewery;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryCafe;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryCampground;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryCarRental;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryEVCharger;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryFireStation;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryFitnessCenter;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryFoodMarket;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryGasStation;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryHospital;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryHotel;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryLaundry;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryLibrary;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryMarina;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryMovieTheater;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryMuseum;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryNationalPark;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryNightlife;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryPark;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryParking;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryPharmacy;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryPolice;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryPostOffice;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryPublicTransport;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryRestaurant;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryRestroom;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategorySchool;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryStadium;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryStore;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryTheater;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryUniversity;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryWinery;
FOUNDATION_EXPORT MKPointOfInterestCategory const MKPointOfInterestCategoryZoo;
@interface MKMapItem : NSObject
@property (nonatomic, readonly) MKPlacemark *placemark;
@property (nonatomic, readonly) BOOL isCurrentLocation;
@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, copy, nullable) NSString *phoneNumber;
@property (nonatomic, nullable) NSURL *url;
- (instancetype)initWithPlacemark:(MKPlacemark *)placemark;
+ (MKMapItem *)mapItemForCurrentLocation;
- (BOOL)openInMapsWithLaunchOptions:(nullable NSDictionary<NSString *, id> *)launchOptions;
+ (BOOL)openMapsWithItems:(NSArray<MKMapItem *> *)mapItems
            launchOptions:(nullable NSDictionary<NSString *, id> *)launchOptions;
@end
@class MKLocalSearch;
NS_SWIFT_NAME(MKLocalSearch.Request)
@interface MKLocalSearchRequest : NSObject <NSCopying>
- (instancetype)initWithNaturalLanguageQuery:(NSString *)naturalLanguageQuery;
@property (nonatomic, copy, nullable) NSString *naturalLanguageQuery;
@property (nonatomic) MKCoordinateRegion region;
@end
NS_SWIFT_NAME(MKLocalSearch.Response)
@interface MKLocalSearchResponse : NSObject
@property (nonatomic, readonly) NSArray<MKMapItem *> *mapItems;
@property (nonatomic, readonly) MKCoordinateRegion boundingRegion;
@end
@interface MKLocalSearch : NSObject
- (instancetype)initWithRequest:(MKLocalSearchRequest *)request;
- (void)startWithCompletionHandler:(void (^)(MKLocalSearchResponse *_Nullable response,
                                             NSError *_Nullable error))completionHandler;
- (void)cancel;
@property (nonatomic, readonly, getter=isSearching) BOOL searching;
@end
NS_ASSUME_NONNULL_END
#endif
