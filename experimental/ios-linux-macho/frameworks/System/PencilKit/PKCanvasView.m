// The canvas: a scroll view with ink under whatever the app puts into it.
//
// The ink is in tiles of 256 pixels at the scale of the zoom, and only where there is some and where it can be seen, so an empty canvas
// needs no memory, scrolling draws only what comes into view, and a finger that moves changes a tile or two. A tile has what is finished,
// and while the finger is down a mask of what the stroke covers so far: ink over it, or for an eraser less of it.
#import "PencilKit_Private.h"
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIGestureRecognizerSubclass.h>

enum { TILE = 256 };

@interface UIScrollView (ApxCanvas)
- (void)_apxStart;
- (UIView *)_apxZoomed;
- (BOOL)_apxCanZoom;
@end

@interface _ApxInkTile : NSObject {
@public
  int x, y;
  uint8_t *done, *live;  // the ink; the mask of the stroke that is being drawn
  ApxInkMask mask;       // of `live`, with what has been touched
  CALayer *layer;
  BOOL stale;            // its layer does not show what it has
}
@end
@implementation _ApxInkTile
- (void)dealloc {
  free(done);
  free(live);
}
@end

// One finger or the pencil draws from the moment it touches. A second finger ends that: it scrolls.
@interface _ApxInkRecognizer : UIGestureRecognizer {
@public
  NSMutableArray<UITouch *> *_new;  // not taken yet
  UITouch *_touch;
  BOOL _pencilOnly;
}
@end
@implementation _ApxInkRecognizer
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  for (UITouch *t in touches) {
    if (_pencilOnly && t.type != UITouchTypePencil) {
      [self ignoreTouch:t forEvent:event];
    } else if (!_touch) {
      _touch = t;
      _new = [NSMutableArray arrayWithObject:t];
      self.state = UIGestureRecognizerStateBegan;
    } else {
      self.state = UIGestureRecognizerStateCancelled;
    }
  }
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (!_touch || ![touches containsObject:_touch]) return;
  self.state = UIGestureRecognizerStateChanged;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (_touch && [touches containsObject:_touch]) self.state = UIGestureRecognizerStateEnded;
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (_touch && [touches containsObject:_touch]) self.state = UIGestureRecognizerStateCancelled;
}
- (void)reset {
  [super reset];
  _touch = nil;
}
// Two fingers on the canvas are its scrolling and zooming, also after the first of them began to draw.
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
  return other.view != self.view || !([other isKindOfClass:UIPanGestureRecognizer.class] || [other isKindOfClass:UIPinchGestureRecognizer.class]);
}
@end

@implementation PKCanvasView {
  PKDrawing *_drawing;
  PKTool *_tool;
  _ApxInkRecognizer *_recognizer;
  UIView *_ink, *_page;
  NSMutableDictionary<NSNumber *, _ApxInkTile *> *_tiles;
  uint8_t *_work;  // a mask of a tile, empty
  double _pixels;  // for each point of the drawing, that the tiles are made for
  BOOL _dark, _telling;
  // What the finger does.
  PKTool *_using;
  NSMutableData *_points;
  NSUInteger _curved;  // so many points of the stroke are in the tiles' masks
  uint32_t _seed;
  double _began;
  NSDate *_date;
  PKDrawing *_before;
}
@dynamic delegate;

- (void)_apxStart {
  [super _apxStart];
  _drawing = [PKDrawing new];
  _tool = [[PKInkingTool alloc] initWithInkType:PKInkTypePen color:UIColor.blackColor];
  _tiles = [NSMutableDictionary dictionary];
  _maximumSupportedContentVersion = PKContentVersionLatest;
  _ink = [[UIView alloc] initWithFrame:CGRectZero];
  _ink.userInteractionEnabled = NO;
  [self insertSubview:_ink atIndex:0];
  _page = [[UIView alloc] initWithFrame:CGRectZero];  // carries the zoom
  _recognizer = [[_ApxInkRecognizer alloc] initWithTarget:self action:@selector(_apxInk:)];
  [self addGestureRecognizer:_recognizer];
  self.multipleTouchEnabled = YES;
  [self _apxFingers];
}
- (void)dealloc { free(_work); }
- (BOOL)canBecomeFirstResponder { return YES; }

// ---- Who draws ----
- (UIGestureRecognizer *)drawingGestureRecognizer { return _recognizer; }
- (void)_apxFingers {
  BOOL fingers = _drawingPolicy != PKCanvasViewDrawingPolicyPencilOnly;  // UNDOCUMENTED: a finger draws by default where there is no pencil
  _recognizer->_pencilOnly = !fingers;
  self.panGestureRecognizer.minimumNumberOfTouches = fingers && _recognizer.enabled ? 2 : 1;
}
- (void)setDrawingPolicy:(PKCanvasViewDrawingPolicy)policy {
  _drawingPolicy = policy;
  [self _apxFingers];
}
- (BOOL)allowsFingerDrawing { return _drawingPolicy != PKCanvasViewDrawingPolicyPencilOnly; }
- (void)setAllowsFingerDrawing:(BOOL)allows {
  self.drawingPolicy = allows ? PKCanvasViewDrawingPolicyAnyInput : PKCanvasViewDrawingPolicyPencilOnly;
}
- (BOOL)isDrawingEnabled { return _recognizer.enabled; }
- (void)setDrawingEnabled:(BOOL)on {
  _recognizer.enabled = on;
  [self _apxFingers];
}
- (void)setRulerActive:(BOOL)active {
  if (active && !_rulerActive) apx_gap("PencilKit: the ruler is not drawn");
  _rulerActive = active;
}
- (PKTool *)tool { return _tool; }
- (void)setTool:(PKTool *)tool { _tool = tool; }
- (void)toolPickerSelectedToolDidChange:(PKToolPicker *)picker { self.tool = picker.selectedTool; }
- (void)toolPickerIsRulerActiveDidChange:(PKToolPicker *)picker { self.rulerActive = picker.rulerActive; }

// ---- The drawing ----
- (PKDrawing *)drawing { return _drawing; }
- (void)setDrawing:(PKDrawing *)drawing {
  if ([drawing isEqual:_drawing]) return;
  [self _apxCancel];
  [self _apxShow:drawing];
}
- (void)_apxShow:(PKDrawing *)drawing {
  // Only the tiles under strokes that came or went are drawn again.
  NSSet *old = [NSSet setWithArray:_drawing.strokes], *new = [NSSet setWithArray:drawing.strokes];
  NSArray *before = _drawing.strokes, *after = drawing.strokes;
  NSUInteger same = 0;
  while (same < before.count && same < after.count && before[same] == after[same]) same++;
  _drawing = drawing;
  for (NSUInteger i = same; i < before.count; i++) {
    if (![new containsObject:before[i]]) [self _apxForget:[before[i] renderBounds]];
  }
  for (NSUInteger i = same; i < after.count; i++) {
    if (![old containsObject:after[i]]) [self _apxForget:[after[i] renderBounds]];
  }
  [self setNeedsLayout];
  [self _apxChanged];
}
- (void)_apxChanged {  // UNDOCUMENTED: also when it is the app that sets another drawing
  id<PKCanvasViewDelegate> d = self.delegate;
  if ([d respondsToSelector:@selector(canvasViewDrawingDidChange:)]) [d canvasViewDrawingDidChange:self];
}
- (void)_apxUndoTo:(PKDrawing *)drawing {
  [self _apxRemember:_drawing];
  [self _apxShow:drawing];
}
- (void)_apxRemember:(PKDrawing *)before { [[self.undoManager prepareWithInvocationTarget:self] _apxUndoTo:before]; }

// ---- Tiles ----
- (UIView *)_apxZoomed {
  if ([self.delegate respondsToSelector:@selector(viewForZoomingInScrollView:)]) return [super _apxZoomed];
  double zoom = _page.transform.a;
  CGSize s = self.contentSize;
  if (s.width <= 0 || s.height <= 0) s = self.bounds.size;
  _page.bounds = CGRectMake(0, 0, s.width / zoom, s.height / zoom);
  _page.center = CGPointMake(s.width / 2, s.height / 2);
  return _page;
}
- (BOOL)_apxCanZoom { return YES; }

- (CGAffineTransform)_apxToPixels { return CGAffineTransformMakeScale(_pixels, _pixels); }
- (NSNumber *)_apxKey:(int)x :(int)y { return @((int64_t)x << 32 | (uint32_t)y); }
- (void)_apxForget:(CGRect)area {
  if (CGRectIsNull(area) || !_pixels) return;
  CGRect r = CGRectInset(CGRectApplyAffineTransform(area, self._apxToPixels), -3, -3);
  for (NSNumber *key in _tiles.allKeys) {
    _ApxInkTile *t = _tiles[key];
    if (!CGRectIntersectsRect(r, CGRectMake(t->x * TILE, t->y * TILE, TILE, TILE))) continue;
    [t->layer removeFromSuperlayer];
    [_tiles removeObjectForKey:key];
  }
}
- (void)_apxForgetAll {
  for (_ApxInkTile *t in _tiles.allValues) [t->layer removeFromSuperlayer];
  [_tiles removeAllObjects];
}
- (_ApxInkTile *)_apxTile:(int)x :(int)y {
  NSNumber *key = [self _apxKey:x:y];
  _ApxInkTile *t = _tiles[key];
  if (t) return t;
  t = [_ApxInkTile new];
  t->x = x;
  t->y = y;
  t->mask = (ApxInkMask){.x = x * TILE, .y = y * TILE, .w = TILE, .h = TILE};
  _tiles[key] = t;
  CGRect own = CGRectMake(x * TILE - 2, y * TILE - 2, TILE + 4, TILE + 4);
  if (!_work) _work = calloc(TILE, TILE);
  ApxInkMask m = t->mask;
  m.a = _work;
  for (PKStroke *s in _drawing.strokes) {
    if (!CGRectIntersectsRect(own, CGRectApplyAffineTransform(s.renderBounds, self._apxToPixels))) continue;
    if (!t->done) t->done = calloc(TILE * TILE, 4);
    apx_stroke_over(s, t->done, &m, self._apxToPixels, _dark);
  }
  t->stale = t->done != NULL;
  return t;
}
- (void)_apxFill:(_ApxInkTile *)t {
  if (!t->stale) return;
  t->stale = NO;
  uint8_t *pixels = t->done;
  static uint8_t shown[TILE * TILE * 4];
  if (t->live && t->mask.x1 > t->mask.x0) {
    if (pixels) memcpy(shown, pixels, sizeof shown);
    else memset(shown, 0, sizeof shown);
    pixels = shown;
    if ([_using isKindOfClass:PKInkingTool.class]) {
      double rgba[4];
      apx_ink_color(((PKInkingTool *)_using).ink, _dark, rgba);
      apx_ink_over(shown, &t->mask, rgba);
    } else {
      apx_ink_away(shown, &t->mask);
    }
  }
  if (!pixels) return;
  if (!t->layer) {
    double side = TILE / self._apxScreen;
    t->layer = [CALayer layer];
    t->layer.frame = CGRectMake(t->x * side, t->y * side, side, side);
    t->layer.contentsScale = self._apxScreen;
    [_ink.layer addSublayer:t->layer];
  }
  CGImageRef image = apx_ink_image(pixels, TILE, TILE);
  t->layer.contents = (__bridge_transfer id)image;
}
- (double)_apxScreen { return self.window.screen.scale ?: UIScreen.mainScreen.scale; }
- (void)layoutSubviews {
  [super layoutSubviews];
  [self _apxLayTiles];
}
- (void)_apxLayTiles {
  double zoom = self.zoomScale, screen = self._apxScreen;
  BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
  if (!(zoom > 0)) zoom = 1;
  if (_pixels != zoom * screen || dark != _dark) {
    [self _apxCancel];
    [self _apxForgetAll];
    _pixels = zoom * screen;
    _dark = dark;
  }
  CGRect b = self.bounds;
  if (CGRectIsEmpty(b) || !self.window) return;
  int x0 = floor(CGRectGetMinX(b) * screen / TILE), x1 = floor((CGRectGetMaxX(b) * screen - 1) / TILE);
  int y0 = floor(CGRectGetMinY(b) * screen / TILE), y1 = floor((CGRectGetMaxY(b) * screen - 1) / TILE);
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (NSNumber *key in _tiles.allKeys) {
    _ApxInkTile *t = _tiles[key];
    if (t->x >= x0 - 1 && t->x <= x1 + 1 && t->y >= y0 - 1 && t->y <= y1 + 1) continue;
    [t->layer removeFromSuperlayer];
    [_tiles removeObjectForKey:key];
  }
  BOOL drew = NO;
  for (int y = y0; y <= y1; y++) {
    for (int x = x0; x <= x1; x++) {
      _ApxInkTile *t = [self _apxTile:x:y];
      drew |= t->stale;
      [self _apxFill:t];
    }
  }
  [CATransaction commit];
  if (!drew || _telling) return;
  _telling = YES;
  dispatch_async(dispatch_get_main_queue(), ^{
    self->_telling = NO;
    id<PKCanvasViewDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(canvasViewDidFinishRendering:)]) [d canvasViewDidFinishRendering:self];
  });
}
- (void)traitCollectionDidChange:(UITraitCollection *)before {
  [super traitCollectionDidChange:before];
  [self setNeedsLayout];
}

// ---- What the finger does ----
- (void)_apxLine:(const ApxPoint *)p count:(NSUInteger)n from:(double)u to:(double)v look:(const ApxInkLook *)look {
  double r = 0;
  CGRect all = CGRectNull;
  for (NSUInteger i = u > 1 ? (NSUInteger)u - 1 : 0; i < n && i <= v + 1; i++) {
    r = fmax(r, fmax(p[i].w, p[i].h) / 2);
    all = CGRectUnion(all, CGRectMake(p[i].x, p[i].y, 0.01, 0.01));
  }
  all = CGRectInset(CGRectApplyAffineTransform(CGRectInset(all, -r, -r), self._apxToPixels), -2, -2);
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (int y = floor(CGRectGetMinY(all) / TILE); y <= floor(CGRectGetMaxY(all) / TILE); y++) {
    for (int x = floor(CGRectGetMinX(all) / TILE); x <= floor(CGRectGetMaxX(all) / TILE); x++) {
      _ApxInkTile *t = _tiles[[self _apxKey:x:y]];  // one that cannot be seen is not there
      if (!t) continue;
      if (!t->live) t->live = calloc(TILE, TILE);
      t->mask.a = t->live;
      apx_ink_curve(&t->mask, p, n, u, v, self._apxToPixels, look);
      t->stale = YES;
      [self _apxFill:t];
    }
  }
  [CATransaction commit];
}
- (void)_apxClean {
  for (_ApxInkTile *t in _tiles.allValues) {
    if (!t->live) continue;
    free(t->live);
    t->live = NULL;
    t->mask.a = NULL;
    t->mask.x0 = t->mask.x1 = t->mask.y0 = t->mask.y1 = 0;
    t->stale = YES;
    if (t->done || !t->layer) continue;
    [t->layer removeFromSuperlayer];
    t->layer = nil;
  }
  _using = nil;
  _points = nil;
  _before = nil;
  [self setNeedsLayout];
}
- (void)_apxCancel {
  if (!_using) return;
  PKDrawing *before = _before;
  [self _apxClean];
  if (before != _drawing) [self _apxShow:before];
  id<PKCanvasViewDelegate> d = self.delegate;
  if ([d respondsToSelector:@selector(canvasViewDidEndUsingTool:)]) [d canvasViewDidEndUsingTool:self];
}
- (void)_apxTake:(UITouch *)touch {
  CGPoint at = [touch preciseLocationInView:self];
  double zoom = _pixels / self._apxScreen;
  ApxPoint p = {.x = at.x / zoom, .y = at.y / zoom, .time = touch.timestamp - _began, .force = 1, .altitude = M_PI_2, .opacity = 1, .second = 1};
  if (touch.type == UITouchTypePencil) p.force = touch.force, p.azimuth = [touch azimuthAngleInView:self], p.altitude = touch.altitudeAngle;
  if ([_using isKindOfClass:PKInkingTool.class]) {
    PKInkingTool *t = (PKInkingTool *)_using;
    double w = t.width;
    if (touch.type == UITouchTypePencil && ![t.inkType isEqual:PKInkTypeMonoline]) w *= 0.6 + 0.4 * fmin(2, p.force);
    p.w = p.h = w;
    if ([t.inkType isEqual:PKInkTypeMarker]) p.h = w * 0.6;
    if ([t.inkType isEqual:PKInkTypeFountainPen] || [t.inkType isEqual:PKInkTypeReed]) p.h = w * 0.3, p.azimuth = t.azimuth;
  } else {
    p.w = p.h = ((PKEraserTool *)_using).width;
    if (((PKEraserTool *)_using).eraserType == PKEraserTypeBitmap) p.w = p.h = p.w / zoom;  // as wide on the screen at any zoom: UNDOCUMENTED
  }
  NSUInteger n = _points.length / sizeof p;
  const ApxPoint *last = n ? (const ApxPoint *)_points.bytes + n - 1 : NULL;
  if (last && hypot(last->x - p.x, last->y - p.y) * _pixels < 1) return;
  [_points appendBytes:&p length:sizeof p];
}
// The curve up to the last point but one does not change any more.
- (void)_apxProgress {
  const ApxPoint *p = _points.bytes;
  NSUInteger n = _points.length / sizeof(ApxPoint);
  if (!n) return;
  if ([_using isKindOfClass:PKEraserTool.class] && ((PKEraserTool *)_using).eraserType == PKEraserTypeVector) {
    NSUInteger from = _curved ? _curved - 1 : 0, count = n - from;
    CGPoint *line = malloc(count * sizeof *line);
    for (NSUInteger i = 0; i < count; i++) line[i] = CGPointMake(p[from + i].x, p[from + i].y);
    NSMutableArray *left = [NSMutableArray array];
    for (PKStroke *s in _drawing.strokes) {
      if (![s _apxTouches:line count:count radius:p[0].w / 2]) [left addObject:s];
    }
    free(line);
    _curved = n;
    if (left.count < _drawing.strokes.count) [self _apxShow:[[PKDrawing alloc] initWithStrokes:left]];
    return;
  }
  ApxInkLook look = {0};
  if ([_using isKindOfClass:PKInkingTool.class]) look = apx_ink_look(((PKInkingTool *)_using).inkType, _seed, self._apxToPixels);
  if (n == 1) {
    [self _apxLine:p count:1 from:0 to:0 look:&look];
  } else if (n >= 3 && _curved < n - 2) {
    [self _apxLine:p count:n from:_curved to:n - 2 look:&look];
    _curved = n - 2;
  }
}
- (void)_apxInk:(_ApxInkRecognizer *)r {
  id<PKCanvasViewDelegate> d = self.delegate;
  if (r.state == UIGestureRecognizerStateBegan) {
    [self _apxCancel];
    if ([_tool isKindOfClass:PKLassoTool.class]) {
      apx_gap("PencilKit: the lasso selects nothing");
      return;
    }
    if (_pixels != self.zoomScale * self._apxScreen) [self _apxLayTiles];  // zoomed, and not laid out since
    _using = _tool;
    _points = [NSMutableData data];
    _curved = 0;
    _seed = arc4random();
    _date = [NSDate date];
    _before = _drawing;
    _began = r->_touch.timestamp;
    if ([d respondsToSelector:@selector(canvasViewDidBeginUsingTool:)]) [d canvasViewDidBeginUsingTool:self];
  }
  if (!_using) return;
  if (r.state == UIGestureRecognizerStateCancelled || r.state == UIGestureRecognizerStateFailed) {
    [self _apxCancel];
    return;
  }
  if (r->_touch) [self _apxTake:r->_touch];
  [self _apxProgress];
  if (r.state == UIGestureRecognizerStateEnded) [self _apxFinish];
}
- (void)_apxFinish {
  PKTool *tool = _using;
  PKDrawing *before = _before, *now = _drawing;
  NSData *points = [_points copy];
  if (!points.length) {
  } else if ([tool isKindOfClass:PKInkingTool.class]) {
    PKStrokePath *path = [[PKStrokePath alloc] _initApx:points date:_date];
    now = [_drawing drawingByAppendingStrokes:@[ [[PKStroke alloc] initWithInk:((PKInkingTool *)tool).ink strokePath:path
                                                                    transform:CGAffineTransformIdentity mask:nil randomSeed:_seed] ]];
  } else if (((PKEraserTool *)tool).eraserType != PKEraserTypeVector) {
    now = [self _apxWithout:points];
  }
  [self _apxClean];
  if (now != _drawing) [self _apxShow:now];
  if (now != before) [self _apxRemember:before];
  id<PKCanvasViewDelegate> d = self.delegate;
  if ([d respondsToSelector:@selector(canvasViewDidEndUsingTool:)]) [d canvasViewDidEndUsingTool:self];
}
// Every stroke under the eraser is masked: by what the mask had, without the way of the eraser.
- (PKDrawing *)_apxWithout:(NSData *)points {
  const ApxPoint *p = points.bytes;
  NSUInteger n = points.length / sizeof *p;
  double r = p[0].w / 2;
  NSMutableData *line = [NSMutableData dataWithLength:n * sizeof(CGPoint)];
  CGPoint *l = line.mutableBytes;
  CGMutablePathRef way = CGPathCreateMutable();
  for (NSUInteger i = 0; i < n; i++) {
    l[i] = CGPointMake(p[i].x, p[i].y);
    if (!i) {
      CGPathMoveToPoint(way, NULL, p[0].x, p[0].y);
      if (n == 1) CGPathAddLineToPoint(way, NULL, p[0].x + 0.01, p[0].y);
      continue;
    }
    ApxPoint half = apx_point_at(p, n, i - 0.5);
    CGPathAddLineToPoint(way, NULL, half.x, half.y);
    CGPoint at = i + 1 < n ? CGPointMake((p[i - 1].x + 4 * p[i].x + p[i + 1].x) / 6, (p[i - 1].y + 4 * p[i].y + p[i + 1].y) / 6) : l[i];
    CGPathAddLineToPoint(way, NULL, at.x, at.y);
  }
  CGPathRef area = CGPathCreateCopyByStrokingPath(way, NULL, 2 * r, kCGLineCapRound, kCGLineJoinRound, 1);
  CGPathRelease(way);
  NSMutableArray *left = [NSMutableArray array];
  BOOL changed = NO;
  for (PKStroke *s in _drawing.strokes) {
    if (![s _apxTouches:l count:n radius:r]) {
      [left addObject:s];
      continue;
    }
    changed = YES;
    CGAffineTransform back = CGAffineTransformInvert(s.transform);
    CGPathRef own = CGPathCreateCopyByTransformingPath(area, &back);
    UIBezierPath *mask = s.mask ?: [UIBezierPath bezierPathWithRect:CGRectInset(CGRectApplyAffineTransform(s.renderBounds, back), -4, -4)];
    CGPathRef rest = CGPathCreateCopyBySubtractingPath(mask.CGPath, own, mask.usesEvenOddFillRule);
    PKStroke *masked = [s _apxMasked:[UIBezierPath bezierPathWithCGPath:rest]];
    CGPathRelease(own);
    CGPathRelease(rest);
    if (masked._apxShows) [left addObject:masked];
  }
  CGPathRelease(area);
  return changed ? [[PKDrawing alloc] initWithStrokes:left] : _drawing;
}
@end
