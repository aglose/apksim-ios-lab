// A map of latitudes and longitudes only. _origin (the map point at the view's top left corner) and _scale (map points
// per point of the view) are its state; the region that an app sets grows to the view's shape, as on iOS.
#import "MapKit_Private.h"

NSString *const MKMapViewDefaultAnnotationViewReuseIdentifier = @"MKMapViewDefaultAnnotationViewReuseIdentifier";

// ---- Annotation views ----
@implementation MKAnnotationView
- (instancetype)initWithAnnotation:(id<MKAnnotation>)annotation reuseIdentifier:(NSString *)identifier {
  if ((self = [super initWithFrame:CGRectZero])) {
    _annotation = annotation;
    _reuseIdentifier = [identifier copy];
    _enabled = YES;
  }
  return self;
}
- (void)prepareForReuse {
  self.selected = NO;
  [_apxCallout removeFromSuperview];
  _apxCallout = nil;
}
- (void)prepareForDisplay {}
- (void)setImage:(UIImage *)image {
  _image = image;
  UIImageView *view = (UIImageView *)[self viewWithTag:0x6d6b];
  if (!view) {
    view = [UIImageView new];
    view.tag = 0x6d6b;
    [self insertSubview:view atIndex:0];
  }
  view.image = image;
  self.bounds = view.frame = (CGRect){CGPointZero, image.size};
}
- (void)setSelected:(BOOL)selected { [self setSelected:selected animated:NO]; }
// The callout's own parts are read while it is open.
- (BOOL)isAccessibilityElement { return !_apxCallout; }
- (NSString *)accessibilityLabel {
  NSString *own = [super accessibilityLabel];
  if (own) return own;
  NSString *title = [_annotation respondsToSelector:@selector(title)] ? _annotation.title : nil;
  NSString *subtitle = [_annotation respondsToSelector:@selector(subtitle)] ? _annotation.subtitle : nil;
  return title.length && subtitle.length ? [NSString stringWithFormat:@"%@, %@", title, subtitle] : title ?: subtitle;
}
- (void)setSelected:(BOOL)selected animated:(BOOL)animated { _selected = selected; }
@end
@implementation MKPinAnnotationView
- (instancetype)initWithAnnotation:(id<MKAnnotation>)annotation reuseIdentifier:(NSString *)identifier {
  if ((self = [super initWithAnnotation:annotation reuseIdentifier:identifier])) {
    self.backgroundColor = UIColor.clearColor;
    self.bounds = CGRectMake(0, 0, 20, 36);
    self.centerOffset = CGPointMake(0, -18);
    _pinTintColor = UIColor.systemRedColor;
  }
  return self;
}
- (void)setPinTintColor:(UIColor *)color {
  _pinTintColor = color ?: UIColor.systemRedColor;
  [self setNeedsDisplay];
}
- (void)setPinColor:(MKPinAnnotationColor)color {
  _pinColor = color;
  self.pinTintColor = color == MKPinAnnotationColorGreen    ? UIColor.systemGreenColor
                      : color == MKPinAnnotationColorPurple ? UIColor.systemPurpleColor
                                                            : UIColor.systemRedColor;
}
- (void)drawRect:(CGRect)rect {
  [UIColor.grayColor setFill];
  UIRectFill(CGRectMake(9, 16, 2, 20));
  [_pinTintColor setFill];
  [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(2, 1, 16, 16)] fill];
}
@end
@implementation MKMarkerAnnotationView
- (instancetype)initWithAnnotation:(id<MKAnnotation>)annotation reuseIdentifier:(NSString *)identifier {
  if ((self = [super initWithAnnotation:annotation reuseIdentifier:identifier])) {
    self.backgroundColor = UIColor.clearColor;
    self.bounds = CGRectMake(0, 0, 28, 34);
    self.centerOffset = CGPointMake(0, -17);
  }
  return self;
}
#define REDRAWN(Setter, type, ivar) - (void)set##Setter:(type)v { ivar = [v copy]; [self setNeedsDisplay]; }
REDRAWN(MarkerTintColor, UIColor *, _markerTintColor)
REDRAWN(GlyphTintColor, UIColor *, _glyphTintColor)
REDRAWN(GlyphText, NSString *, _glyphText)
- (void)setGlyphImage:(UIImage *)image {
  _glyphImage = image;
  [self setNeedsDisplay];
}
- (void)drawRect:(CGRect)rect {
  [_markerTintColor ?: UIColor.systemRedColor setFill];
  UIBezierPath *tip = [UIBezierPath bezierPath];
  [tip moveToPoint:CGPointMake(8, 25)];
  [tip addLineToPoint:CGPointMake(20, 25)];
  [tip addLineToPoint:CGPointMake(14, 34)];
  [tip closePath];
  [tip fill];
  [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 28, 28)] fill];
  UIColor *glyph = _glyphTintColor ?: UIColor.whiteColor;
  [glyph setFill];
  if (_glyphImage) {
    [[_glyphImage imageWithTintColor:glyph] drawInRect:CGRectMake(6, 6, 16, 16)];
  } else if (_glyphText.length) {
    NSDictionary *a = @{NSFontAttributeName : [UIFont boldSystemFontOfSize:13], NSForegroundColorAttributeName : glyph};
    CGSize s = [_glyphText sizeWithAttributes:a];
    [_glyphText drawAtPoint:CGPointMake(14 - s.width / 2, 14 - s.height / 2) withAttributes:a];
  } else {
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(9, 9, 10, 10)] fill];
  }
}
@end
@interface ApxUserDot : MKAnnotationView
@end
@implementation ApxUserDot
- (instancetype)initWithAnnotation:(id<MKAnnotation>)annotation reuseIdentifier:(NSString *)identifier {
  if ((self = [super initWithAnnotation:annotation reuseIdentifier:identifier])) {
    self.bounds = CGRectMake(0, 0, 22, 22);
    self.layer.cornerRadius = 11;
    self.layer.borderWidth = 3;
    self.layer.borderColor = UIColor.whiteColor.CGColor;
    self.backgroundColor = UIColor.systemBlueColor;
  }
  return self;
}
@end

// ---- The ground ----
@interface ApxMapGround : UIView
@property (nonatomic, weak) MKMapView *map;
@end
@interface MKMapView () <CLLocationManagerDelegate, UIGestureRecognizerDelegate>
- (void)_apxMapDrawGround:(CGSize)size;
@end
@implementation ApxMapGround
- (void)drawRect:(CGRect)rect { [_map _apxMapDrawGround:self.bounds.size]; }
@end

@implementation MKMapView {
  ApxMapGround *_ground;
  MKMapPoint _origin;
  double _scale;
  BOOL _placed;               // _origin and _scale are for the view's size
  MKMapRect _wanted;          // asked for before there was a size
  NSMutableArray *_annotations, *_selected, *_overlays;
  NSMapTable *_views, *_renderers;  // by annotation and by overlay, compared by pointer
  NSMutableDictionary<NSString *, NSMutableArray *> *_unused;
  NSMutableDictionary<NSString *, Class> *_classes;
  CLLocationManager *_manager;
}
@synthesize userLocation = _userLocation;
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxMapStart];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [super initWithCoder:coder])) [self _apxMapStart];
  return self;
}
- (void)_apxMapStart {
  apx_gap("MKMapView draws no map (a grid of coordinates with the app's annotations and overlays)");
  self.clipsToBounds = YES;
  _annotations = [NSMutableArray array];
  _selected = [NSMutableArray array];
  _overlays = [NSMutableArray array];
  NSPointerFunctionsOptions identity = NSPointerFunctionsStrongMemory | NSPointerFunctionsObjectPointerPersonality;
  _views = [NSMapTable mapTableWithKeyOptions:identity valueOptions:NSPointerFunctionsStrongMemory];
  _renderers = [NSMapTable mapTableWithKeyOptions:identity valueOptions:NSPointerFunctionsStrongMemory];
  _unused = [NSMutableDictionary dictionary];
  _classes = [@{MKMapViewDefaultAnnotationViewReuseIdentifier : [MKMarkerAnnotationView class]} mutableCopy];
  _userLocation = [MKUserLocation new];
  _zoomEnabled = _scrollEnabled = _rotateEnabled = _pitchEnabled = _showsCompass = _showsBuildings = YES;
  _wanted = apx_rect_of_region(
      MKCoordinateRegionMake(CLLocationCoordinate2DMake(37.13, -95.79), MKCoordinateSpanMake(60, 60)));
  _ground = [[ApxMapGround alloc] initWithFrame:self.bounds];
  _ground.map = self;
  _ground.contentMode = UIViewContentModeRedraw;
  [self addSubview:_ground];
  UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(_apxMapPan:)];
  UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(_apxMapPinch:)];
  UITapGestureRecognizer *twice = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_apxMapZoomIn:)];
  twice.numberOfTapsRequired = 2;
  UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_apxMapTap:)];
  for (UIGestureRecognizer *g in @[ pan, pinch, twice, tap ]) {
    g.delegate = self;
    if (g == pan || g == pinch) g.cancelsTouchesInView = YES;
    [self addGestureRecognizer:g];
  }
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
  return ![touch.view isKindOfClass:[UIControl class]];
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGSize size = self.bounds.size;
  if (size.width <= 0 || size.height <= 0) return;
  if (_placed && CGSizeEqualToSize(size, _ground.bounds.size)) return;
  MKMapRect shown = _placed ? [self visibleMapRect] : _wanted;
  _ground.frame = self.bounds;
  _placed = YES;
  [self _apxMapFit:shown insets:UIEdgeInsetsZero];
  [self _apxMapMoved];
  if ([_delegate respondsToSelector:@selector(mapView:regionDidChangeAnimated:)])
    [_delegate mapView:self regionDidChangeAnimated:NO];
}

// ---- The region ----
- (void)_apxMapFit:(MKMapRect)r insets:(UIEdgeInsets)insets {
  CGSize size = _ground.bounds.size;
  double w = MAX(1, size.width - insets.left - insets.right), h = MAX(1, size.height - insets.top - insets.bottom);
  // From a few metres to the whole world.
  _scale = MIN(MKMapSizeWorld.width / size.width, MAX(0.5, MAX(r.size.width / w, r.size.height / h)));
  MKMapPoint middle = apx_middle(r);
  _origin.x = middle.x - (insets.left + w / 2) * _scale;
  _origin.y = middle.y - (insets.top + h / 2) * _scale;
  [self _apxMapClamp];
}
- (void)_apxMapClamp {
  double high = _ground.bounds.size.height * _scale;
  _origin.y = high >= MKMapSizeWorld.height ? (MKMapSizeWorld.height - high) / 2
                                            : MIN(MKMapSizeWorld.height - high, MAX(0, _origin.y));
  double world = MKMapSizeWorld.width, middle = _origin.x + _ground.bounds.size.width * _scale / 2;
  if (middle < 0 || middle > world) _origin.x -= floor(middle / world) * world;
}
- (void)_apxMapChange:(BOOL)animated by:(void (^)(void))change {
  id<MKMapViewDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(mapView:regionWillChangeAnimated:)])
    [d mapView:self regionWillChangeAnimated:animated];
  change();
  [self _apxMapMoved];
  void (^done)(void) = ^{
    if ([d respondsToSelector:@selector(mapView:regionDidChangeAnimated:)])
      [d mapView:self regionDidChangeAnimated:animated];
  };
  if (animated) ApxAfter(0.3, done);
  else done();
}
- (void)setVisibleMapRect:(MKMapRect)r { [self setVisibleMapRect:r edgePadding:UIEdgeInsetsZero animated:NO]; }
- (void)setVisibleMapRect:(MKMapRect)r animated:(BOOL)animated {
  [self setVisibleMapRect:r edgePadding:UIEdgeInsetsZero animated:animated];
}
- (void)setVisibleMapRect:(MKMapRect)r edgePadding:(UIEdgeInsets)insets animated:(BOOL)animated {
  if (MKMapRectIsNull(r)) return;
  if (!_placed) _wanted = r;
  else [self _apxMapChange:animated by:^{ [self _apxMapFit:r insets:insets]; }];
}
- (MKMapRect)visibleMapRect {
  if (!_placed) return _wanted;
  CGSize s = _ground.bounds.size;
  return (MKMapRect){_origin, {s.width * _scale, s.height * _scale}};
}
- (void)setRegion:(MKCoordinateRegion)region { [self setRegion:region animated:NO]; }
- (void)setRegion:(MKCoordinateRegion)region animated:(BOOL)animated {
  MKCoordinateSpan s = region.span;
  if (!CLLocationCoordinate2DIsValid(region.center) || !(s.latitudeDelta >= 0) || !(s.longitudeDelta >= 0) ||
      s.latitudeDelta > 180 || s.longitudeDelta > 360)
    [NSException raise:NSInvalidArgumentException
                format:@"Invalid Region <center:%+.8f, %+.8f span:%+.8f, %+.8f>", region.center.latitude,
                       region.center.longitude, s.latitudeDelta, s.longitudeDelta];
  [self setVisibleMapRect:apx_rect_of_region(region) animated:animated];
}
- (MKCoordinateRegion)region { return MKCoordinateRegionForMapRect([self visibleMapRect]); }
- (MKCoordinateRegion)regionThatFits:(MKCoordinateRegion)region {
  if (!_placed) return region;
  MKMapPoint origin = _origin;
  double scale = _scale;
  [self _apxMapFit:apx_rect_of_region(region) insets:UIEdgeInsetsZero];
  MKCoordinateRegion fits = self.region;
  _origin = origin;
  _scale = scale;
  return fits;
}
- (void)setCenterCoordinate:(CLLocationCoordinate2D)c { [self setCenterCoordinate:c animated:NO]; }
- (void)setCenterCoordinate:(CLLocationCoordinate2D)c animated:(BOOL)animated {
  MKMapRect r = [self visibleMapRect];
  MKMapPoint p = MKMapPointForCoordinate(c);
  r.origin = (MKMapPoint){p.x - r.size.width / 2, p.y - r.size.height / 2};
  [self setVisibleMapRect:r animated:animated];
}
- (CLLocationCoordinate2D)centerCoordinate { return MKCoordinateForMapPoint(apx_middle([self visibleMapRect])); }
// The world goes on to both sides. This brings x to the copy of it that is nearest to the view's middle.
- (double)_apxMapTurn:(double)x {
  double away = x - _origin.x - _ground.bounds.size.width * _scale / 2;
  return -MKMapSizeWorld.width * round(away / MKMapSizeWorld.width);
}
- (CGPoint)_apxMapPlace:(MKMapPoint)p {
  return CGPointMake((p.x + [self _apxMapTurn:p.x] - _origin.x) / _scale, (p.y - _origin.y) / _scale);
}
- (CGPoint)convertCoordinate:(CLLocationCoordinate2D)c toPointToView:(UIView *)view {
  [self layoutIfNeeded];
  CGPoint p = [self _apxMapPlace:MKMapPointForCoordinate(c)];
  return view ? [self convertPoint:p toView:view] : p;
}
- (CLLocationCoordinate2D)convertPoint:(CGPoint)p toCoordinateFromView:(UIView *)view {
  [self layoutIfNeeded];
  if (view) p = [self convertPoint:p fromView:view];
  return MKCoordinateForMapPoint((MKMapPoint){_origin.x + p.x * _scale, _origin.y + p.y * _scale});
}
- (void)setMapType:(MKMapType)type {
  _mapType = type;
  [_ground setNeedsDisplay];
}

// ---- Fingers ----
- (void)_apxMapFinger:(UIGestureRecognizer *)g {
  id<MKMapViewDelegate> d = _delegate;
  if (g.state == UIGestureRecognizerStateBegan) {
    self.userTrackingMode = MKUserTrackingModeNone;
    if ([d respondsToSelector:@selector(mapView:regionWillChangeAnimated:)])
      [d mapView:self regionWillChangeAnimated:NO];
  }
  [self _apxMapMoved];
  if (g.state >= UIGestureRecognizerStateEnded && [d respondsToSelector:@selector(mapView:regionDidChangeAnimated:)])
    [d mapView:self regionDidChangeAnimated:NO];
}
- (void)_apxMapPan:(UIPanGestureRecognizer *)g {
  if (!_scrollEnabled) return;
  CGPoint t = [g translationInView:self];
  [g setTranslation:CGPointZero inView:self];
  _origin.x -= t.x * _scale;
  _origin.y -= t.y * _scale;
  [self _apxMapClamp];
  [self _apxMapFinger:g];
}
- (void)_apxMapZoom:(double)factor at:(CGPoint)p {
  double scale = MIN(MKMapSizeWorld.width / _ground.bounds.size.width, MAX(0.5, _scale / factor));
  _origin.x += p.x * (_scale - scale);
  _origin.y += p.y * (_scale - scale);
  _scale = scale;
  [self _apxMapClamp];
}
- (void)_apxMapPinch:(UIPinchGestureRecognizer *)g {
  if (!_zoomEnabled || g.scale <= 0) return;
  [self _apxMapZoom:g.scale at:[g locationInView:self]];
  g.scale = 1;
  [self _apxMapFinger:g];
}
- (void)_apxMapZoomIn:(UITapGestureRecognizer *)g {
  if (_zoomEnabled) [self _apxMapChange:YES by:^{ [self _apxMapZoom:2 at:[g locationInView:self]]; }];
}
- (void)_apxMapTap:(UITapGestureRecognizer *)g {
  CGPoint p = [g locationInView:self];
  for (id<MKAnnotation> a in _annotations.reverseObjectEnumerator) {
    MKAnnotationView *v = [_views objectForKey:a];
    if (!v || v.hidden || !v.enabled) continue;
    if (v.apxCallout && CGRectContainsPoint([v.apxCallout convertRect:v.apxCallout.bounds toView:self], p)) return;
    if (CGRectContainsPoint(CGRectInset(v.frame, -8, -8), p)) {
      [self selectAnnotation:a animated:YES];
      return;
    }
  }
  for (id<MKAnnotation> a in [_selected copy]) [self deselectAnnotation:a animated:YES];
}

// ---- Annotations ----
- (NSArray *)annotations { return [_annotations copy]; }
- (void)addAnnotation:(id<MKAnnotation>)a { [self addAnnotations:@[ a ]]; }
- (void)addAnnotations:(NSArray *)more {
  NSMutableArray *views = [NSMutableArray array];
  for (id<MKAnnotation> a in more) {
    if ([_views objectForKey:a]) continue;
    [_annotations addObject:a];
    MKAnnotationView *v = nil;
    if ([_delegate respondsToSelector:@selector(mapView:viewForAnnotation:)])
      v = [_delegate mapView:self viewForAnnotation:a];
    if (!v && a == (id)_userLocation) v = [[ApxUserDot alloc] initWithAnnotation:a reuseIdentifier:nil];
    if (!v)
      v = [self dequeueReusableAnnotationViewWithIdentifier:MKMapViewDefaultAnnotationViewReuseIdentifier
                                              forAnnotation:a];
    v.annotation = a;
    [v prepareForDisplay];
    [_views setObject:v forKey:a];
    [self addSubview:v];
    if ([(id)a respondsToSelector:@selector(setCoordinate:)])
      [(NSObject *)a addObserver:self forKeyPath:@"coordinate" options:0 context:(void *)&MKMapSizeWorld];
    [views addObject:v];
  }
  [self _apxMapPlaceViews];
  if (views.count && [_delegate respondsToSelector:@selector(mapView:didAddAnnotationViews:)])
    [_delegate mapView:self didAddAnnotationViews:views];
}
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
  if (context == (void *)&MKMapSizeWorld) ApxOnMain(^{ [self _apxMapPlaceViews]; });
  else [super observeValueForKeyPath:path ofObject:object change:change context:context];
}
- (void)_apxMapDrop:(id<MKAnnotation>)a {
  if ([(id)a respondsToSelector:@selector(setCoordinate:)])
    [(NSObject *)a removeObserver:self forKeyPath:@"coordinate" context:(void *)&MKMapSizeWorld];
}
- (void)dealloc {
  for (id<MKAnnotation> a in _annotations) [self _apxMapDrop:a];
}
- (void)removeAnnotation:(id<MKAnnotation>)a { [self removeAnnotations:@[ a ]]; }
- (void)removeAnnotations:(NSArray *)gone {
  for (id<MKAnnotation> a in [gone copy]) {
    MKAnnotationView *v = [_views objectForKey:a];
    if (!v) continue;
    [self _apxMapDrop:a];
    [_annotations removeObjectIdenticalTo:a];
    [_selected removeObjectIdenticalTo:a];
    [_views removeObjectForKey:a];
    [v removeFromSuperview];
    [v prepareForReuse];
    if (!v.reuseIdentifier) continue;
    if (!_unused[v.reuseIdentifier]) _unused[v.reuseIdentifier] = [NSMutableArray array];
    [_unused[v.reuseIdentifier] addObject:v];
  }
}
- (MKAnnotationView *)viewForAnnotation:(id<MKAnnotation>)a { return a ? [_views objectForKey:a] : nil; }
- (void)registerClass:(Class)type forAnnotationViewWithReuseIdentifier:(NSString *)identifier {
  if (type) _classes[identifier] = type;
  else [_classes removeObjectForKey:identifier];
}
- (MKAnnotationView *)dequeueReusableAnnotationViewWithIdentifier:(NSString *)identifier {
  MKAnnotationView *v = [_unused[identifier] lastObject];
  if (v) [_unused[identifier] removeLastObject];
  return v;
}
- (MKAnnotationView *)dequeueReusableAnnotationViewWithIdentifier:(NSString *)identifier
                                                    forAnnotation:(id<MKAnnotation>)a {
  MKAnnotationView *v = [self dequeueReusableAnnotationViewWithIdentifier:identifier];
  Class type = _classes[identifier];
  if (!v && !type)
    [NSException
         raise:NSInvalidArgumentException
        format:@"unable to dequeue an annotation view with identifier %@ - must register a class for the identifier",
               identifier];
  if (!v) v = [[type alloc] initWithAnnotation:a reuseIdentifier:identifier];
  v.annotation = a;
  return v;
}
- (void)_apxMapPlaceViews {
  if (!_placed) return;
  CGRect near = CGRectInset(self.bounds, -100, -100);
  for (id<MKAnnotation> a in _annotations) {
    MKAnnotationView *v = [_views objectForKey:a];
    CLLocationCoordinate2D c = a.coordinate;
    CGPoint p = CLLocationCoordinate2DIsValid(c) ? [self _apxMapPlace:MKMapPointForCoordinate(c)] : CGPointMake(-1e6, 0);
    BOOL seen = CGRectContainsPoint(near, p);
    v.hidden = !seen;
    if (seen) v.center = CGPointMake(p.x + v.centerOffset.x, p.y + v.centerOffset.y);
  }
}
- (void)_apxMapMoved {
  if (!_placed) return;
  [self _apxMapPlaceViews];
  [_ground setNeedsDisplay];
  if ([_delegate respondsToSelector:@selector(mapViewDidChangeVisibleRegion:)])
    [_delegate mapViewDidChangeVisibleRegion:self];
}

// ---- Selection and callouts ----
- (NSArray *)selectedAnnotations { return [_selected copy]; }
- (void)setSelectedAnnotations:(NSArray *)annotations {
  for (id<MKAnnotation> a in [_selected copy]) [self deselectAnnotation:a animated:NO];
  if (annotations.count) [self selectAnnotation:annotations.firstObject animated:NO];
}
- (void)selectAnnotation:(id<MKAnnotation>)a animated:(BOOL)animated {
  MKAnnotationView *v = [self viewForAnnotation:a];
  if (!v || [_selected indexOfObjectIdenticalTo:a] != NSNotFound) return;
  for (id<MKAnnotation> old in [_selected copy]) [self deselectAnnotation:old animated:animated];
  [_selected addObject:a];
  [v setSelected:YES animated:animated];
  [self bringSubviewToFront:v];
  if (v.canShowCallout && [(id)a respondsToSelector:@selector(title)] && a.title.length) [self _apxMapOpenCallout:v];
  if ([_delegate respondsToSelector:@selector(mapView:didSelectAnnotationView:)])
    [_delegate mapView:self didSelectAnnotationView:v];
}
- (void)deselectAnnotation:(id<MKAnnotation>)a animated:(BOOL)animated {
  if (!a || [_selected indexOfObjectIdenticalTo:a] == NSNotFound) return;
  MKAnnotationView *v = [self viewForAnnotation:a];
  [_selected removeObjectIdenticalTo:a];
  [v setSelected:NO animated:animated];
  [v.apxCallout removeFromSuperview];
  v.apxCallout = nil;
  if ([_delegate respondsToSelector:@selector(mapView:didDeselectAnnotationView:)])
    [_delegate mapView:self didDeselectAnnotationView:v];
}
- (void)_apxMapOpenCallout:(MKAnnotationView *)v {
  id<MKAnnotation> a = v.annotation;
  UIStackView *text = [[UIStackView alloc] init];
  text.axis = UILayoutConstraintAxisVertical;
  UILabel *title = [UILabel new];
  title.text = a.title;
  title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
  [text addArrangedSubview:title];
  if (v.detailCalloutAccessoryView) {
    [text addArrangedSubview:v.detailCalloutAccessoryView];
  } else if ([(id)a respondsToSelector:@selector(subtitle)] && a.subtitle.length) {
    UILabel *subtitle = [UILabel new];
    subtitle.text = a.subtitle;
    subtitle.font = [UIFont systemFontOfSize:12];
    subtitle.textColor = UIColor.secondaryLabelColor;
    [text addArrangedSubview:subtitle];
  }
  UIStackView *row = [[UIStackView alloc] init];
  row.alignment = UIStackViewAlignmentCenter;
  row.spacing = 8;
  for (UIView *one in [NSArray arrayWithObjects:text, v.rightCalloutAccessoryView, nil]) [row addArrangedSubview:one];
  if (v.leftCalloutAccessoryView) [row insertArrangedSubview:v.leftCalloutAccessoryView atIndex:0];
  for (UIView *one in
       [NSArray arrayWithObjects:v.leftCalloutAccessoryView ?: (id)row, v.rightCalloutAccessoryView, nil])
    if ([one isKindOfClass:[UIControl class]]) {
      [(UIControl *)one removeTarget:self action:@selector(_apxMapAccessory:)
                    forControlEvents:UIControlEventTouchUpInside];
      [(UIControl *)one addTarget:self action:@selector(_apxMapAccessory:) forControlEvents:UIControlEventTouchUpInside];
    }
  CGSize s = [row systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
  UIView *box =
      [[UIView alloc] initWithFrame:CGRectMake(0, 0, MIN(self.bounds.size.width - 20, s.width + 24), s.height + 16)];
  box.backgroundColor = UIColor.systemBackgroundColor;
  box.layer.cornerRadius = 10;
  box.layer.shadowOpacity = 0.25;
  box.layer.shadowRadius = 6;
  row.frame = CGRectInset(box.bounds, 12, 8);
  [box addSubview:row];
  v.apxCallout = box;
  [v addSubview:box];
  box.center =
      CGPointMake(v.bounds.size.width / 2 + v.calloutOffset.x, -box.bounds.size.height / 2 - 6 + v.calloutOffset.y);
}
- (void)_apxMapAccessory:(UIControl *)control {
  MKAnnotationView *v = [self viewForAnnotation:_selected.firstObject];
  if (v && [_delegate respondsToSelector:@selector(mapView:annotationView:calloutAccessoryControlTapped:)])
    [_delegate mapView:self annotationView:v calloutAccessoryControlTapped:control];
}
// The callout is outside of its annotation's view, and it may have a button.
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:p withEvent:event];
  if (!hit) return nil;  // hidden, without interaction, or outside of the map
  MKAnnotationView *v = [self viewForAnnotation:_selected.firstObject];
  UIView *box = v.hidden ? nil : v.apxCallout;
  return (box ? [box hitTest:[box convertPoint:p fromView:self] withEvent:event] : nil) ?: hit;
}
- (void)showAnnotations:(NSArray *)annotations animated:(BOOL)animated {
  NSMutableArray *more = [NSMutableArray array];
  MKMapRect all = MKMapRectNull;
  for (id<MKAnnotation> a in annotations) {
    if (![_views objectForKey:a]) [more addObject:a];
    if (CLLocationCoordinate2DIsValid(a.coordinate))
      all = MKMapRectUnion(all, (MKMapRect){MKMapPointForCoordinate(a.coordinate), {0, 0}});
  }
  [self addAnnotations:more];
  if (MKMapRectIsNull(all)) return;
  double least = 1000 * MKMapPointsPerMeterAtLatitude(MKCoordinateForMapPoint(apx_middle(all)).latitude);
  double dx = MAX(0, least - all.size.width) / 2 + all.size.width * 0.1,
         dy = MAX(0, least - all.size.height) / 2 + all.size.height * 0.1;
  [self setVisibleMapRect:MKMapRectInset(all, -dx, -dy) edgePadding:UIEdgeInsetsMake(40, 20, 20, 20) animated:animated];
}

// ---- Overlays ----
- (NSArray *)overlays { return [_overlays copy]; }
- (void)addOverlay:(id<MKOverlay>)o { [self addOverlays:@[ o ]]; }
- (void)addOverlay:(id<MKOverlay>)o level:(MKOverlayLevel)level { [self addOverlays:@[ o ]]; }
// Asked again until there is one: an overlay may be there before the delegate is, or before its data.
- (MKOverlayRenderer *)_apxMapRenderer:(id<MKOverlay>)o {
  MKOverlayRenderer *r = [_renderers objectForKey:o];
  if (r || ![_delegate respondsToSelector:@selector(mapView:rendererForOverlay:)]) return r;
  if ((r = [_delegate mapView:self rendererForOverlay:o])) {
    r._apxGround = _ground;
    [_renderers setObject:r forKey:o];
  }
  return r;
}
- (void)addOverlays:(NSArray *)more {
  for (id<MKOverlay> o in more) {
    if ([_overlays indexOfObjectIdenticalTo:o] != NSNotFound) continue;
    [_overlays addObject:o];
    [self _apxMapRenderer:o];
  }
  [_ground setNeedsDisplay];
}
- (void)removeOverlay:(id<MKOverlay>)o { [self removeOverlays:@[ o ]]; }
- (void)removeOverlays:(NSArray *)gone {
  for (id<MKOverlay> o in [gone copy]) {
    MKOverlayRenderer *r = [_renderers objectForKey:o];
    r._apxGround = nil;
    [_overlays removeObjectIdenticalTo:o];
    [_renderers removeObjectForKey:o];
  }
  [_ground setNeedsDisplay];
}
- (MKOverlayRenderer *)rendererForOverlay:(id<MKOverlay>)o { return [_renderers objectForKey:o]; }

// Lines at round degrees, a few to a screen, with their names at the edges.
- (void)_apxMapDrawGround:(CGSize)size {
  CGContextRef context = UIGraphicsGetCurrentContext();
  BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark || _mapType == MKMapTypeSatellite ||
              _mapType == MKMapTypeHybrid;
  [dark ? [UIColor colorWithRed:0.13 green:0.15 blue:0.18 alpha:1]
        : [UIColor colorWithRed:0.97 green:0.95 blue:0.91 alpha:1] setFill];
  UIRectFill((CGRect){CGPointZero, size});
  if (!_placed) return;
  BOOL replaced = NO;
  for (id<MKOverlay> o in _overlays)
    if ([o respondsToSelector:@selector(canReplaceMapContent)] && [o canReplaceMapContent]) { replaced = YES; break; }
  if (!replaced) {
    MKCoordinateRegion region = self.region;
    double wide = region.span.longitudeDelta * 100 / size.width, step = pow(10, floor(log10(wide)));
    step *= wide / step > 5 ? 10 : wide / step > 2 ? 5 : 2;
    UIColor *line =
        dark ? [UIColor colorWithWhite:1 alpha:0.15] : [UIColor colorWithRed:0.72 green:0.8 blue:0.88 alpha:1];
    NSDictionary *a = @{
      NSFontAttributeName : [UIFont systemFontOfSize:9],
      NSForegroundColorAttributeName : [dark ? UIColor.whiteColor : UIColor.blackColor colorWithAlphaComponent:0.45]
    };
    int digits = MAX(0, (int)ceil(-log10(step)));
    double west = _origin.x / MKMapSizeWorld.width * 360 - 180, east = west + region.span.longitudeDelta;
    double north = MKCoordinateForMapPoint(_origin).latitude;
    double south = MKCoordinateForMapPoint((MKMapPoint){_origin.x, _origin.y + size.height * _scale}).latitude;
    [line setFill];
    for (double v = ceil(west / step) * step; v <= east; v += step) {
      CGFloat x = ((v + 180) / 360 * MKMapSizeWorld.width - _origin.x) / _scale;
      UIRectFill(CGRectMake(round(x), 0, 1, size.height));
      double shown = v - 360 * floor((v + 180) / 360);
      [[NSString stringWithFormat:@"%.*f°%@", digits, fabs(shown), shown < 0 ? @"W" : @"E"]
             drawAtPoint:CGPointMake(x + 3, size.height - 14)
          withAttributes:a];
      [line setFill];
    }
    for (double v = ceil(south / step) * step; v <= north; v += step) {
      CGFloat y = [self _apxMapPlace:MKMapPointForCoordinate(CLLocationCoordinate2DMake(v, 0))].y;
      UIRectFill(CGRectMake(0, round(y), size.width, 1));
      [[NSString stringWithFormat:@"%.*f°%@", digits, fabs(v), v < 0 ? @"S" : @"N"] drawAtPoint:CGPointMake(3, y + 2)
                                                                                 withAttributes:a];
      [line setFill];
    }
  }
  MKMapRect seen = [self visibleMapRect];
  MKZoomScale zoomScale = _scale > 0 ? (MKZoomScale)(1.0 / _scale) : 1.0;
  for (id<MKOverlay> o in [_overlays copy]) {  // the delegate may change them
    MKOverlayRenderer *renderer = [self _apxMapRenderer:o];
    if (!renderer) continue;
    MKMapRect bounds = o.boundingMapRect;
    BOOL world = bounds.size.width >= MKMapSizeWorld.width;
    double turn = world ? 0 : [self _apxMapTurn:apx_middle(bounds).x];  // the same for all points, or the shape is torn
    MKMapRect r = MKMapRectInset(bounds, -20 * _scale, -20 * _scale);
    r.origin.x += turn;
    if (!world && !MKMapRectIntersectsRect(seen, r)) continue;
    if ([renderer isKindOfClass:MKOverlayPathRenderer.class]) {
      [renderer apxDraw:context place:^(MKMapPoint p) {
        return CGPointMake((p.x + turn - self->_origin.x) / self->_scale, (p.y - self->_origin.y) / self->_scale);
      }];
    } else {
      MKMapRect drawRect = world ? seen : (MKMapRect){{seen.origin.x - turn, seen.origin.y}, seen.size};
      [renderer _apxDrawInContext:context mapRect:drawRect zoomScale:zoomScale origin:_origin turn:turn scale:_scale];
    }
  }
}

// ---- Where the user is ----
- (void)setShowsUserLocation:(BOOL)shows {
  if (_showsUserLocation == shows) return;
  _showsUserLocation = shows;
  _userLocation.updating = shows;
  if (shows) {
    if (!_manager) _manager = [CLLocationManager new];
    _manager.delegate = self;
    [_manager startUpdatingLocation];
  } else {
    [_manager stopUpdatingLocation];
    [self removeAnnotation:_userLocation];
  }
}
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
  if (!_showsUserLocation) return;
  _userLocation.location = locations.lastObject;
  if (![_views objectForKey:_userLocation]) [self addAnnotation:_userLocation];
  [self _apxMapPlaceViews];
  if (_userTrackingMode != MKUserTrackingModeNone) [self setCenterCoordinate:_userLocation.coordinate animated:YES];
  if ([_delegate respondsToSelector:@selector(mapView:didUpdateUserLocation:)])
    [_delegate mapView:self didUpdateUserLocation:_userLocation];
}
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
  if ([_delegate respondsToSelector:@selector(mapView:didFailToLocateUserWithError:)])
    [_delegate mapView:self didFailToLocateUserWithError:error];
}
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
  if (_showsUserLocation) [manager startUpdatingLocation];
}
- (void)setUserTrackingMode:(MKUserTrackingMode)mode { [self setUserTrackingMode:mode animated:NO]; }
- (void)setUserTrackingMode:(MKUserTrackingMode)mode animated:(BOOL)animated {
  _userTrackingMode = mode;
  if (mode == MKUserTrackingModeNone) return;
  self.showsUserLocation = YES;
  if (_userLocation.location) [self setCenterCoordinate:_userLocation.coordinate animated:animated];
}
@end
