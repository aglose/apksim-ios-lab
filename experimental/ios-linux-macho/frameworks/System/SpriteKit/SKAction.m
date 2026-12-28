// Actions. An SKAction is a recipe that any number of nodes can run; an ApxRun is one of them on its way through it.
#import "SpriteKit_Private.h"

// Called with how far the action is, from 0 to 1 with its timing applied, and with the seconds since its begin. The last call has 1.
typedef void (^ApxStep)(SKNode *n, double p, double t);
typedef ApxStep (^ApxStart)(SKNode *n);  // when a node begins with it; nil: this node has nothing that it could change
typedef enum { kLeaf, kSequence, kGroup, kRepeat } Kind;

@interface SKAction () {
 @public
  Kind _kind;
  ApxStart _start;
  SKAction * (^_back)(void);
  void (^_stopped)(SKNode *n);
  NSArray<SKAction *> *_parts;
  NSUInteger _count;     // of a repetition; 0: for ever
  double _natural, _range;
}
@end

@implementation SKAction
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
  if ((self = [super init])) _speed = 1;
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder { return [self init]; }
- (void)encodeWithCoder:(NSCoder *)coder { apx_gap("SpriteKit: an action in an archive does nothing"); }
- (id)copyWithZone:(NSZone *)zone {
  SKAction *a = [self.class new];
  a->_kind = _kind, a->_start = _start, a->_back = _back, a->_stopped = _stopped, a->_parts = _parts, a->_count = _count;
  a->_natural = _natural, a->_range = _range, a->_duration = _duration, a->_timingMode = _timingMode, a->_timingFunction = _timingFunction, a->_speed = _speed;
  return a;
}
- (SKActionTimingFunction)timingFunction { return _timingFunction ?: ^(float t) { return t; }; }
static SKAction *leaf(double duration, ApxStart start, SKAction * (^back)(void)) {
  SKAction *a = [SKAction new];
  a->_duration = a->_natural = duration > 0 ? duration : 0;
  a->_start = start, a->_back = back;
  return a;
}
static SKAction *many(Kind kind, NSArray<SKAction *> *parts, NSUInteger count, double duration) {
  SKAction *a = [SKAction new];
  a->_kind = kind, a->_parts = [parts copy], a->_count = count;
  a->_duration = a->_natural = duration;
  return a;
}
// UNDOCUMENTED: the curves of the timing modes.
static double eased(SKAction *a, double p) {
  if (a->_timingFunction) return a->_timingFunction(p);
  switch (a->_timingMode) {
    case SKActionTimingEaseIn: return p * p;
    case SKActionTimingEaseOut: return p * (2 - p);
    case SKActionTimingEaseInEaseOut: return p * p * (3 - 2 * p);
    default: return p;
  }
}
- (SKAction *)reversedAction {
  SKAction *a;
  if (_kind != kLeaf) {
    NSMutableArray *parts = [NSMutableArray new];
    for (SKAction *p in _kind == kSequence ? _parts.reverseObjectEnumerator : _parts.objectEnumerator) [parts addObject:p.reversedAction];
    a = many(_kind, parts, _count, _natural);
  } else {
    a = _back ? _back() : [self copy];
  }
  a->_duration = _duration, a->_timingMode = _timingMode, a->_timingFunction = _timingFunction, a->_speed = _speed;
  return a;
}

// ---- Numbers of a node ----
#define SPRITE(n) [n isKindOfClass:SKSpriteNode.class]
#define IS(kind) ((void)n, [n isKindOfClass:kind.class])
// Adds, so that several such actions can work on one property.
#define BY(kind, property, by) ^ApxStep(SKNode *n) { \
    if (!IS(kind)) return nil; \
    __block double was = 0; \
    return ^(SKNode *m, double p, double t) { ((kind *)m).property += (by) * (p - was), was = p; }; \
  }
#define TO(kind, property, to) ^ApxStep(SKNode *n) { \
    if (!IS(kind)) return nil; \
    double from = ((kind *)n).property; \
    return ^(SKNode *m, double p, double t) { ((kind *)m).property = from + ((to) - from) * p; }; \
  }
#define STAYS(d) ^{ return [SKAction waitForDuration:(d)]; }  // the way back of what has none
+ (SKAction *)moveByX:(CGFloat)x y:(CGFloat)y duration:(NSTimeInterval)d {
  return leaf(d, ^ApxStep(SKNode *n) {
    __block double was = 0;
    return ^(SKNode *m, double p, double t) {
      CGPoint at = m.position;
      m.position = CGPointMake(at.x + x * (p - was), at.y + y * (p - was));
      was = p;
    };
  }, ^{ return [SKAction moveByX:-x y:-y duration:d]; });
}
+ (SKAction *)moveBy:(CGVector)v duration:(NSTimeInterval)d { return [self moveByX:v.dx y:v.dy duration:d]; }
static SKAction *moveTo(CGPoint to, BOOL x, BOOL y, double d) {
  return leaf(d, ^ApxStep(SKNode *n) {
    CGPoint from = n.position;
    return ^(SKNode *m, double p, double t) {
      CGPoint at = m.position;
      if (x) at.x = from.x + (to.x - from.x) * p;
      if (y) at.y = from.y + (to.y - from.y) * p;
      m.position = at;
    };
  }, STAYS(d));
}
+ (SKAction *)moveTo:(CGPoint)to duration:(NSTimeInterval)d { return moveTo(to, YES, YES, d); }
+ (SKAction *)moveToX:(CGFloat)x duration:(NSTimeInterval)d { return moveTo(CGPointMake(x, 0), YES, NO, d); }
+ (SKAction *)moveToY:(CGFloat)y duration:(NSTimeInterval)d { return moveTo(CGPointMake(0, y), NO, YES, d); }
+ (SKAction *)rotateByAngle:(CGFloat)a duration:(NSTimeInterval)d { return leaf(d, BY(SKNode, zRotation, a), ^{ return [SKAction rotateByAngle:-a duration:d]; }); }
+ (SKAction *)rotateToAngle:(CGFloat)a duration:(NSTimeInterval)d { return leaf(d, TO(SKNode, zRotation, a), STAYS(d)); }
+ (SKAction *)rotateToAngle:(CGFloat)a duration:(NSTimeInterval)d shortestUnitArc:(BOOL)shortest {
  if (!shortest) return [self rotateToAngle:a duration:d];
  return leaf(d, ^ApxStep(SKNode *n) {
    double from = n.zRotation, by = remainder(a - from, 2 * M_PI);
    return ^(SKNode *m, double p, double t) { m.zRotation = from + by * p; };
  }, STAYS(d));
}
+ (SKAction *)speedBy:(CGFloat)v duration:(NSTimeInterval)d { return leaf(d, BY(SKNode, speed, v), ^{ return [SKAction speedBy:-v duration:d]; }); }
+ (SKAction *)speedTo:(CGFloat)v duration:(NSTimeInterval)d { return leaf(d, TO(SKNode, speed, v), STAYS(d)); }
+ (SKAction *)scaleBy:(CGFloat)s duration:(NSTimeInterval)d { return [self scaleXBy:s y:s duration:d]; }
// UNDOCUMENTED in a sense: the pages speak of an amount to add; "scale by 2" makes a node twice as large here.
+ (SKAction *)scaleXBy:(CGFloat)x y:(CGFloat)y duration:(NSTimeInterval)d {
  return leaf(d, ^ApxStep(SKNode *n) {
    __block double wasX = 1, wasY = 1;
    return ^(SKNode *m, double p, double t) {
      double nowX = 1 + (x - 1) * p, nowY = 1 + (y - 1) * p;
      if (wasX) m.xScale *= nowX / wasX;
      if (wasY) m.yScale *= nowY / wasY;
      wasX = nowX, wasY = nowY;
    };
  }, ^{ return [SKAction scaleXBy:x ? 1 / x : 1 y:y ? 1 / y : 1 duration:d]; });
}
+ (SKAction *)scaleXTo:(CGFloat)x y:(CGFloat)y duration:(NSTimeInterval)d { return [self group:@[[self scaleXTo:x duration:d], [self scaleYTo:y duration:d]]]; }
+ (SKAction *)scaleTo:(CGFloat)s duration:(NSTimeInterval)d {
  return leaf(d, ^ApxStep(SKNode *n) {
    double x = n.xScale, y = n.yScale;
    return ^(SKNode *m, double p, double t) { m.xScale = x + (s - x) * p, m.yScale = y + (s - y) * p; };
  }, STAYS(d));
}
+ (SKAction *)scaleXTo:(CGFloat)x duration:(NSTimeInterval)d { return leaf(d, TO(SKNode, xScale, x), STAYS(d)); }
+ (SKAction *)scaleYTo:(CGFloat)y duration:(NSTimeInterval)d { return leaf(d, TO(SKNode, yScale, y), STAYS(d)); }
+ (SKAction *)scaleToSize:(CGSize)size duration:(NSTimeInterval)d {
  return leaf(d, ^ApxStep(SKNode *n) {
    CGRect own = [n _apxBounds];
    if (CGRectIsNull(own) || !own.size.width || !own.size.height) return nil;
    double x = n.xScale, y = n.yScale, toX = size.width / own.size.width, toY = size.height / own.size.height;
    return ^(SKNode *m, double p, double t) { m.xScale = x + (toX - x) * p, m.yScale = y + (toY - y) * p; };
  }, STAYS(d));
}
+ (SKAction *)fadeInWithDuration:(NSTimeInterval)d { return leaf(d, TO(SKNode, alpha, 1), ^{ return [SKAction fadeOutWithDuration:d]; }); }
+ (SKAction *)fadeOutWithDuration:(NSTimeInterval)d { return leaf(d, TO(SKNode, alpha, 0), ^{ return [SKAction fadeInWithDuration:d]; }); }
+ (SKAction *)fadeAlphaBy:(CGFloat)v duration:(NSTimeInterval)d { return leaf(d, BY(SKNode, alpha, v), ^{ return [SKAction fadeAlphaBy:-v duration:d]; }); }
+ (SKAction *)fadeAlphaTo:(CGFloat)v duration:(NSTimeInterval)d { return leaf(d, TO(SKNode, alpha, v), STAYS(d)); }
+ (SKAction *)hide { return leaf(0, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { m.hidden = YES; }; }, ^{ return [SKAction unhide]; }); }
+ (SKAction *)unhide { return leaf(0, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { m.hidden = NO; }; }, ^{ return [SKAction hide]; }); }
+ (SKAction *)removeFromParent { return leaf(0, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { [m removeFromParent]; }; }, nil); }

// ---- Along a path ----
typedef struct { CGPoint at; double far; } Mark;  // a point of the flattened path, and the way up to it
static NSData *marks(CGPathRef path) {
  NSMutableData *all = [NSMutableData new];
  __block CGPoint last = CGPointZero, first = CGPointZero;
  __block double far = 0;
  void (^add)(CGPoint, BOOL) = ^(CGPoint p, BOOL drawn) {
    if (all.length / sizeof(Mark) >= 20000) return;
    if (drawn) far += hypot(p.x - last.x, p.y - last.y);
    last = p;
    [all appendBytes:&(Mark){p, far} length:sizeof(Mark)];
  };
  if (path) CGPathApplyWithBlock(path, ^(const CGPathElement *e) {
    const CGPoint *q = e->points;
    CGPoint a = last;
    switch (e->type) {
      case kCGPathElementMoveToPoint: first = q[0], add(q[0], NO); break;
      case kCGPathElementAddLineToPoint: add(q[0], YES); break;
      case kCGPathElementAddQuadCurveToPoint:
        for (int i = 1; i <= 24; i++) {
          double t = i / 24., u = 1 - t;
          add(CGPointMake(u * u * a.x + 2 * u * t * q[0].x + t * t * q[1].x, u * u * a.y + 2 * u * t * q[0].y + t * t * q[1].y), YES);
        }
        break;
      case kCGPathElementAddCurveToPoint:
        for (int i = 1; i <= 24; i++) {
          double t = i / 24., u = 1 - t, b0 = u * u * u, b1 = 3 * u * u * t, b2 = 3 * u * t * t, b3 = t * t * t;
          add(CGPointMake(b0 * a.x + b1 * q[0].x + b2 * q[1].x + b3 * q[2].x, b0 * a.y + b1 * q[0].y + b2 * q[1].y + b3 * q[2].y), YES);
        }
        break;
      case kCGPathElementCloseSubpath: add(first, YES); break;
    }
  });
  return all;
}
static double length(NSData *all) { return all.length ? ((const Mark *)(all.bytes + all.length))[-1].far : 0; }
static SKAction *follow(NSData *all, BOOL offset, BOOL orient, double d, BOOL back) {
  return leaf(d, ^ApxStep(SKNode *n) {
    long count = all.length / sizeof(Mark);
    if (!count) return nil;
    CGPoint from = offset ? n.position : CGPointZero, zero = offset ? ((const Mark *)all.bytes)[back ? count - 1 : 0].at : CGPointZero;
    if (offset && !back) zero = CGPointZero;  // the points are offsets themselves; backwards it begins where the path ends
    return ^(SKNode *m, double p, double t) {
      const Mark *k = all.bytes;
      double to = fmin(1, fmax(0, back ? 1 - p : p)) * k[count - 1].far;
      long low = 0, high = count - 1;
      while (low < high) {
        long middle = (low + high) / 2;
        if (k[middle].far < to) low = middle + 1; else high = middle;
      }
      Mark b = k[low], a = k[low ? low - 1 : 0];
      double way = b.far - a.far, f = way > 0 ? (to - a.far) / way : 1;
      m.position = CGPointMake(from.x - zero.x + a.at.x + (b.at.x - a.at.x) * f, from.y - zero.y + a.at.y + (b.at.y - a.at.y) * f);
      if (!orient) return;
      if (way <= 0 && low + 1 < count) a = b, b = k[low + 1];
      double dx = b.at.x - a.at.x, dy = b.at.y - a.at.y;
      if (dx || dy) m.zRotation = atan2(back ? -dy : dy, back ? -dx : dx) - M_PI_2;  // UNDOCUMENTED: the node's top goes ahead
    };
  }, ^{ return follow(all, offset, orient, d, !back); });
}
+ (SKAction *)followPath:(CGPathRef)path asOffset:(BOOL)offset orientToPath:(BOOL)orient duration:(NSTimeInterval)d { return follow(marks(path), offset, orient, d, NO); }
+ (SKAction *)followPath:(CGPathRef)path asOffset:(BOOL)offset orientToPath:(BOOL)orient speed:(CGFloat)speed {
  NSData *all = marks(path);
  return follow(all, offset, orient, speed > 0 ? length(all) / speed : 0, NO);
}
+ (SKAction *)followPath:(CGPathRef)path duration:(NSTimeInterval)d { return [self followPath:path asOffset:YES orientToPath:YES duration:d]; }
+ (SKAction *)followPath:(CGPathRef)path speed:(CGFloat)speed { return [self followPath:path asOffset:YES orientToPath:YES speed:speed]; }

// ---- Sprites ----
static void resize(SKSpriteNode *m, double w, double h) { m.size = CGSizeMake(w, h); }
+ (SKAction *)resizeByWidth:(CGFloat)w height:(CGFloat)h duration:(NSTimeInterval)d {
  return leaf(d, ^ApxStep(SKNode *n) {
    if (!SPRITE(n)) return nil;
    __block double was = 0;
    return ^(SKNode *m, double p, double t) {
      CGSize s = ((SKSpriteNode *)m).size;
      resize((SKSpriteNode *)m, s.width + w * (p - was), s.height + h * (p - was));
      was = p;
    };
  }, ^{ return [SKAction resizeByWidth:-w height:-h duration:d]; });
}
static SKAction *resizeTo(double w, double h, double d) {  // -1: stays
  return leaf(d, ^ApxStep(SKNode *n) {
    if (!SPRITE(n)) return nil;
    CGSize from = ((SKSpriteNode *)n).size;
    return ^(SKNode *m, double p, double t) {
      CGSize now = ((SKSpriteNode *)m).size;
      resize((SKSpriteNode *)m, w < 0 ? now.width : from.width + (w - from.width) * p, h < 0 ? now.height : from.height + (h - from.height) * p);
    };
  }, STAYS(d));
}
+ (SKAction *)resizeToWidth:(CGFloat)w duration:(NSTimeInterval)d { return resizeTo(MAX(w, 0), -1, d); }
+ (SKAction *)resizeToHeight:(CGFloat)h duration:(NSTimeInterval)d { return resizeTo(-1, MAX(h, 0), d); }
+ (SKAction *)resizeToWidth:(CGFloat)w height:(CGFloat)h duration:(NSTimeInterval)d { return resizeTo(MAX(w, 0), MAX(h, 0), d); }
+ (SKAction *)setTexture:(SKTexture *)texture { return [self setTexture:texture resize:NO]; }
+ (SKAction *)setTexture:(SKTexture *)texture resize:(BOOL)resize {
  return leaf(0, ^ApxStep(SKNode *n) {
    return !SPRITE(n) ? nil : ^(SKNode *m, double p, double t) {
      ((SKSpriteNode *)m).texture = texture;
      if (resize) ((SKSpriteNode *)m).size = texture.size;
    };
  }, nil);
}
static SKAction *frames(NSArray<SKTexture *> *given, double sec, BOOL resize, BOOL restore, BOOL normal) {
  NSString *key = normal ? @"normalTexture" : @"texture";
  NSArray<SKTexture *> *textures = [given copy];
  NSMapTable<SKNode *, NSArray *> *before = restore ? [NSMapTable weakToStrongObjectsMapTable] : nil;  // for a node that ends it early
  void (^put)(SKNode *) = ^(SKNode *n) {
    NSArray *was = [before objectForKey:n];
    if (!was) return;
    [n setValue:was[0] == NSNull.null ? nil : was[0] forKey:key];
    if (resize) ((SKSpriteNode *)n).size = [was[1] CGSizeValue];
    [before removeObjectForKey:n];
  };
  SKAction *a = leaf(sec * textures.count, ^ApxStep(SKNode *n) {
    if (!SPRITE(n) || !textures.count) return nil;
    SKSpriteNode *s = (SKSpriteNode *)n;
    if (restore) [before setObject:@[[s valueForKey:key] ?: (id)NSNull.null, [NSValue valueWithCGSize:s.size]] forKey:n];
    __block long shown = -1;
    return ^(SKNode *m, double p, double t) {
      long i = MIN((long)(p * textures.count + 1e-6), (long)textures.count - 1);
      if (i != shown && i >= 0) {
        [m setValue:textures[i] forKey:key];
        if (resize) ((SKSpriteNode *)m).size = textures[i].size;
        shown = i;
      }
      if (restore && p >= 1) put(m);
    };
  }, ^{ return frames(textures.reverseObjectEnumerator.allObjects, sec, resize, restore, normal); });
  if (restore) a->_stopped = put;
  return a;
}
+ (SKAction *)animateWithTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec { return [self animateWithTextures:textures timePerFrame:sec resize:NO restore:NO]; }
+ (SKAction *)animateWithTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec resize:(BOOL)resize restore:(BOOL)restore { return frames(textures, sec, resize, restore, NO); }
+ (SKAction *)setNormalTexture:(SKTexture *)texture { return [self setNormalTexture:texture resize:NO]; }
+ (SKAction *)setNormalTexture:(SKTexture *)texture resize:(BOOL)resize {
  return leaf(0, ^ApxStep(SKNode *n) {
    return !SPRITE(n) ? nil : ^(SKNode *m, double p, double t) {
      ((SKSpriteNode *)m).normalTexture = texture;
      if (resize) ((SKSpriteNode *)m).size = texture.size;
    };
  }, nil);
}
+ (SKAction *)animateWithNormalTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec { return [self animateWithNormalTextures:textures timePerFrame:sec resize:NO restore:NO]; }
+ (SKAction *)animateWithNormalTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec resize:(BOOL)resize restore:(BOOL)restore { return frames(textures, sec, resize, restore, YES); }

// ---- Warps ----
#define WARPS(n) [n conformsToProtocol:@protocol(SKWarpable)]
+ (SKAction *)warpTo:(SKWarpGeometry *)warp duration:(NSTimeInterval)sec { return warp ? [self animateWithWarps:@[warp] times:@[@(sec)] restore:NO] : nil; }
+ (SKAction *)animateWithWarps:(NSArray<SKWarpGeometry *> *)warps times:(NSArray<NSNumber *> *)times { return [self animateWithWarps:warps times:times restore:NO]; }
// UNDOCUMENTED: nil for lists of two lengths, for times that go back and for grids that are not alike; a node whose own grid is another one jumps to the first.
+ (SKAction *)animateWithWarps:(NSArray<SKWarpGeometry *> *)warps times:(NSArray<NSNumber *> *)times restore:(BOOL)restore {
  if (!warps.count || warps.count != times.count) return nil;
  for (NSUInteger i = 0; i < warps.count; i++) {
    if (!(times[i].doubleValue >= (i ? times[i - 1].doubleValue : 0)) || !ApxSKWarpBetween(warps[0], warps[i], 1)) return nil;
    if (i && !ApxSKWarpBetween(warps[i - 1], warps[i], 0.5)) return nil;
  }
  warps = [warps copy], times = [times copy];
  double all = times.lastObject.doubleValue;
  NSMapTable<SKNode *, id> *before = restore ? [NSMapTable weakToStrongObjectsMapTable] : nil;
  void (^put)(SKNode *) = !restore ? nil : ^(SKNode *n) {
    id was = [before objectForKey:n];
    if (!was) return;
    ((id<SKWarpable>)n).warpGeometry = was == NSNull.null ? nil : was;
    [before removeObjectForKey:n];
  };
  SKAction *a = leaf(all, ^ApxStep(SKNode *n) {
    if (!WARPS(n)) return nil;
    SKWarpGeometry *from = ((id<SKWarpable>)n).warpGeometry;
    if (restore) [before setObject:from ?: (id)NSNull.null forKey:n];
    return ^(SKNode *m, double p, double t) {
      double now = p * all, last = 0;
      NSUInteger i = 0;
      while (i + 1 < warps.count && now > times[i].doubleValue) last = times[i].doubleValue, i++;
      double part = times[i].doubleValue - last, share = p >= 1 || part <= 0 ? 1 : (now - last) / part;
      ((id<SKWarpable>)m).warpGeometry = ApxSKWarpBetween(i ? warps[i - 1] : from, warps[i], share) ?: warps[i];
      if (restore && p >= 1) put(m);
    };
  }, nil);
  if (restore) a->_stopped = put;
  return a;
}
static SKAction *colorize(UIColor *color, double factor, double d) {
  return leaf(d, ^ApxStep(SKNode *n) {
    if (!SPRITE(n) && !IS(SKLabelNode) && !IS(SKTileMapNode)) return nil;
    SKSpriteNode *s = (id)n;  // the three have the same two properties
    UIColor *from = s.color ?: UIColor.whiteColor;
    double was = s.colorBlendFactor;
    if (color && !was) from = color;  // it had no effect yet
    return ^(SKNode *m, double p, double t) {
      if (color) ((SKSpriteNode *)m).color = ApxSKMix(from, color, p);
      ((SKSpriteNode *)m).colorBlendFactor = was + (factor - was) * p;
    };
  }, STAYS(d));
}
+ (SKAction *)colorizeWithColor:(UIColor *)color colorBlendFactor:(CGFloat)f duration:(NSTimeInterval)d { return colorize(color, f, d); }
+ (SKAction *)colorizeWithColorBlendFactor:(CGFloat)f duration:(NSTimeInterval)d { return colorize(nil, f, d); }

// ---- Physics ----
#define PUSH(d, call, back) leaf(d, ^ApxStep(SKNode *n) { \
    __block double was = 0; \
    return ^(SKNode *m, double p, double t) { double part = p - was; was = p; (void)part; [m.physicsBody call]; }; \
  }, ^{ return [SKAction back duration:d]; })
static CGVector times(CGVector v, double k) { return CGVectorMake(v.dx * k, v.dy * k); }
+ (SKAction *)applyForce:(CGVector)f duration:(NSTimeInterval)d { return PUSH(d, applyForce:f, applyForce:times(f, -1)); }
+ (SKAction *)applyTorque:(CGFloat)f duration:(NSTimeInterval)d { return PUSH(d, applyTorque:f, applyTorque:-f); }
+ (SKAction *)applyForce:(CGVector)f atPoint:(CGPoint)at duration:(NSTimeInterval)d { return PUSH(d, applyForce:f atPoint:at, applyForce:times(f, -1) atPoint:at); }
+ (SKAction *)applyImpulse:(CGVector)f duration:(NSTimeInterval)d { return PUSH(d, applyImpulse:times(f, part), applyImpulse:times(f, -1)); }
+ (SKAction *)applyAngularImpulse:(CGFloat)f duration:(NSTimeInterval)d { return PUSH(d, applyAngularImpulse:f * part, applyAngularImpulse:-f); }
+ (SKAction *)applyImpulse:(CGVector)f atPoint:(CGPoint)at duration:(NSTimeInterval)d { return PUSH(d, applyImpulse:times(f, part) atPoint:at, applyImpulse:times(f, -1) atPoint:at); }
#define BOTH(toName, byName, kind, property) \
  + (SKAction *)toName:(float)v duration:(NSTimeInterval)d { return leaf(d, TO(kind, property, v), STAYS(d)); } \
  + (SKAction *)byName:(float)v duration:(NSTimeInterval)d { return leaf(d, BY(kind, property, v), ^{ return [SKAction byName:-v duration:d]; }); }
BOTH(changeChargeTo, changeChargeBy, SKNode, physicsBody.charge)
BOTH(changeMassTo, changeMassBy, SKNode, physicsBody.mass)
BOTH(strengthTo, strengthBy, SKFieldNode, strength)
BOTH(falloffTo, falloffBy, SKFieldNode, falloff)

// ---- Reaching ----
// Turns the joints between a node and the root, the nearest first, until the node is at the place.
static void reach(SKNode *hand, SKNode *root, CGPoint to) {
  for (int round = 0; round < 12; round++) {
    for (SKNode *joint = hand.parent; joint; joint = joint.parent) {
      SKScene *space = joint.scene;
      CGPoint h = [hand.parent convertPoint:hand.position toNode:space], j = [joint.parent convertPoint:joint.position toNode:space];
      double by = remainder(atan2(to.y - j.y, to.x - j.x) - atan2(h.y - j.y, h.x - j.x), 2 * M_PI), now = joint.zRotation + by;
      SKReachConstraints *limits = joint.reachConstraints;
      if (limits) now = fmax(limits.lowerAngleLimit, fmin(limits.upperAngleLimit, remainder(now, 2 * M_PI)));
      if (isfinite(now)) joint.zRotation = now;
      if (joint == root) break;
    }
    CGPoint h = [hand.parent convertPoint:hand.position toNode:hand.scene];
    if (hypot(h.x - to.x, h.y - to.y) < 0.1) return;
  }
}
static SKAction *reachFor(CGPoint (^where)(SKNode *space), SKNode *root, double d, double velocity) {
  __weak SKNode *weak = root;
  return leaf(d, ^ApxStep(SKNode *n) {
    if (!n.scene || ![n inParentHierarchy:weak]) return nil;
    CGPoint from = [n.parent convertPoint:n.position toNode:n.scene];
    return ^(SKNode *m, double p, double t) {
      if (!m.scene) return;
      CGPoint to = where(m.scene);
      if (velocity > 0) {
        double far = hypot(to.x - from.x, to.y - from.y);
        p = far > 0 ? fmin(1, velocity * t / far) : 1;
      }
      reach(m, weak, CGPointMake(from.x + (to.x - from.x) * p, from.y + (to.y - from.y) * p));
    };
  }, STAYS(d));
}
+ (SKAction *)reachTo:(CGPoint)at rootNode:(SKNode *)root duration:(NSTimeInterval)d { return reachFor(^(SKNode *s) { return at; }, root, d, 0); }
+ (SKAction *)reachToNode:(SKNode *)node rootNode:(SKNode *)root duration:(NSTimeInterval)d {
  __weak SKNode *weak = node;
  return reachFor(^(SKNode *s) { return [weak.parent convertPoint:weak.position toNode:s]; }, root, d, 0);
}
// UNDOCUMENTED: how long the two with a velocity take; as long as the way across a screen of 1000 points.
+ (SKAction *)reachTo:(CGPoint)at rootNode:(SKNode *)root velocity:(CGFloat)v { return reachFor(^(SKNode *s) { return at; }, root, v > 0 ? 1000 / v : 0, v); }
+ (SKAction *)reachToNode:(SKNode *)node rootNode:(SKNode *)root velocity:(CGFloat)v {
  __weak SKNode *weak = node;
  return reachFor(^(SKNode *s) { return [weak.parent convertPoint:weak.position toNode:s]; }, root, v > 0 ? 1000 / v : 0, v);
}

// ---- Sound ----
+ (SKAction *)playSoundFileNamed:(NSString *)name waitForCompletion:(BOOL)wait {
  static NSMutableSet<AVAudioPlayer *> *playing;
  if (!playing) playing = [NSMutableSet new];
  NSURL *url = [NSBundle.mainBundle URLForResource:name withExtension:nil];
  AVAudioPlayer *first = url ? [[AVAudioPlayer alloc] initWithContentsOfURL:url error:NULL] : nil;
  if (!first) NSLog(@"SKAction: Error loading sound resource: \"%@\"", name);
  return leaf(wait ? first.duration : 0, ^ApxStep(SKNode *n) {
    __block BOOL begun = NO;
    return ^(SKNode *m, double p, double t) {
      if (begun || !first) return;
      begun = YES;
      AVAudioPlayer *player = first.playing ? [[AVAudioPlayer alloc] initWithContentsOfURL:url error:NULL] : first;
      if (!player || playing.count > 32) return;
      [playing addObject:player];
      [player play];
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((player.duration + 0.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [playing removeObject:player]; });
    };
  }, nil);
}
#define SOUND(what) leaf(0, ^ApxStep(SKNode *n) { return !IS(SKAudioNode) ? nil : ^(SKNode *m, double p, double t) { [m performSelector:@selector(what)]; }; }, nil)
+ (SKAction *)play { return SOUND(_apxPlay); }
+ (SKAction *)pause { return SOUND(_apxPause); }
+ (SKAction *)stop { return SOUND(_apxStopSound); }
#define KVC(toName, byName, key) \
  + (SKAction *)toName:(float)v duration:(NSTimeInterval)d { \
    return leaf(d, ^ApxStep(SKNode *n) { \
      if (!IS(SKAudioNode)) return nil; \
      double from = [[n valueForKey:key] doubleValue]; \
      return ^(SKNode *m, double p, double t) { [m setValue:@(from + (v - from) * p) forKey:key]; }; \
    }, STAYS(d)); \
  } \
  + (SKAction *)byName:(float)v duration:(NSTimeInterval)d { \
    return leaf(d, ^ApxStep(SKNode *n) { \
      if (!IS(SKAudioNode)) return nil; \
      __block double was = 0; \
      return ^(SKNode *m, double p, double t) { [m setValue:@([[m valueForKey:key] doubleValue] + v * (p - was)) forKey:key], was = p; }; \
    }, ^{ return [SKAction byName:-v duration:d]; }); \
  }
KVC(changeVolumeTo, changeVolumeBy, @"_apxVolume")
KVC(changePlaybackRateTo, changePlaybackRateBy, @"_apxRate")
KVC(stereoPanTo, stereoPanBy, @"_apxPan")
#define SILENT(name) + (SKAction *)name:(float)v duration:(NSTimeInterval)d { \
    apx_gap("SpriteKit: reverb, obstruction and occlusion of sounds"); \
    return [self waitForDuration:d]; \
  }
SILENT(changeObstructionTo) SILENT(changeObstructionBy) SILENT(changeOcclusionTo) SILENT(changeOcclusionBy) SILENT(changeReverbTo) SILENT(changeReverbBy)

// ---- Code ----
+ (SKAction *)runBlock:(dispatch_block_t)block { return leaf(0, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { if (block) block(); }; }, nil); }
+ (SKAction *)runBlock:(dispatch_block_t)block queue:(dispatch_queue_t)queue { return [self runBlock:^{ dispatch_async(queue, block); }]; }
+ (SKAction *)performSelector:(SEL)selector onTarget:(id)target {
  return [self runBlock:^{
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [target performSelector:selector];
  }];
}
+ (SKAction *)customActionWithDuration:(NSTimeInterval)d actionBlock:(void (^)(SKNode *, CGFloat))block {
  return leaf(d, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { block(m, t); }; }, nil);
}
+ (SKAction *)runAction:(SKAction *)action onChildWithName:(NSString *)name {
  return leaf(0, ^ApxStep(SKNode *n) { return ^(SKNode *m, double p, double t) { [[m childNodeWithName:name] runAction:action]; }; },
              ^{ return [SKAction runAction:action.reversedAction onChildWithName:name]; });
}
+ (SKAction *)waitForDuration:(NSTimeInterval)d { return leaf(d, nil, nil); }
+ (SKAction *)waitForDuration:(NSTimeInterval)d withRange:(NSTimeInterval)range {
  SKAction *a = leaf(d, nil, nil);
  a->_range = range;
  return a;
}
static SKAction *fromFile(void) {
  apx_gap("SpriteKit: files of Xcode's scene editor (.sks) are not read");
  return nil;
}
+ (SKAction *)actionNamed:(NSString *)name { return fromFile(); }
+ (SKAction *)actionNamed:(NSString *)name duration:(NSTimeInterval)d { return fromFile(); }
+ (SKAction *)actionNamed:(NSString *)name fromURL:(NSURL *)url { return fromFile(); }
+ (SKAction *)actionNamed:(NSString *)name fromURL:(NSURL *)url duration:(NSTimeInterval)d { return fromFile(); }

// ---- Several ----
+ (SKAction *)sequence:(NSArray<SKAction *> *)actions {
  double all = 0;
  for (SKAction *a in actions) all += a->_duration;
  return many(kSequence, actions, 1, all);
}
+ (SKAction *)group:(NSArray<SKAction *> *)actions {
  double all = 0;
  for (SKAction *a in actions) all = MAX(all, a->_duration);
  return many(kGroup, actions, 1, all);
}
+ (SKAction *)repeatAction:(SKAction *)action count:(NSUInteger)count { return many(kRepeat, count ? @[action] : @[], MAX(count, 1), action->_duration * count); }
+ (SKAction *)repeatActionForever:(SKAction *)action { return many(kRepeat, @[action], 0, INFINITY); }
- (BOOL)_apxRunsOn:(SKNode *)node { return YES; }
@end

@implementation ApxRun {
  SKAction *_a;
  ApxStep _step;
  double _t, _length;
  BOOL _begun;
  NSUInteger _i;                    // which of a sequence, or how often
  ApxRun *_inner;
  NSMutableArray<ApxRun *> *_together;
  __unsafe_unretained ApxRun *_owner;  // the one that this is a part of
}
static BOOL ended(ApxRun *r) {
  for (; r; r = r->_owner) if (r->_gone) return YES;
  return NO;
}
static ApxRun *part(SKAction *a, ApxRun *owner) {
  ApxRun *r = [[ApxRun alloc] initWith:a];
  r->_owner = owner;
  return r;
}
- (instancetype)initWith:(SKAction *)action {
  if ((self = [super init])) _a = action;
  return self;
}
- (SKAction *)action { return _a; }
- (void)stop:(SKNode *)node {
  if (_begun && _a->_stopped) _a->_stopped(node);
  [_inner stop:node];
  for (ApxRun *r in _together) [r stop:node];
}
- (double)go:(double)dt on:(SKNode *)node {
  double rate = _a.speed;
  if (_a->_kind == kLeaf) {
    if (!_begun) {
      _begun = YES;
      _length = MAX(0, _a.duration + (_a->_range ? (ApxSKRandom() - 0.5) * _a->_range : 0));
      _step = _a->_start ? _a->_start(node) : nil;
    }
    _t += dt * rate;
    BOOL over = _t >= _length;
    if (_step) _step(node, over ? eased(_a, 1) : eased(_a, _t / _length), MIN(_t, _length));
    return !over ? -1 : rate > 0 ? (_t - _length) / rate : 0;
  }
  if (_a.duration > 0 && _a->_natural > 0 && isfinite(_a->_natural)) rate *= _a->_natural / _a.duration;  // somebody set another duration
  if (rate <= 0) return -1;
  dt *= rate;
  NSArray<SKAction *> *parts = _a->_parts;
  if (_a->_kind == kGroup) {
    if (!_together) {
      _together = [NSMutableArray new];
      for (SKAction *a in parts) [_together addObject:part(a, self)];
    }
    double least = dt;
    for (ApxRun *r in [_together copy]) {
      if (ended(self)) break;
      double left = [r go:dt on:node];
      if (left >= 0) [_together removeObjectIdenticalTo:r], least = MIN(least, left);
    }
    return _together.count ? -1 : least / rate;
  }
  BOOL sequence = _a->_kind == kSequence;
  NSUInteger count = sequence ? parts.count : parts.count ? _a->_count : 1;
  if (!parts.count) return dt / rate;
  for (int rounds = 0; !count || _i < count; rounds++) {
    if (rounds > 10000) return -1;
    if (!_inner) _inner = part(sequence ? parts[_i] : parts[0], self);
    double left = [_inner go:dt on:node];
    if (left < 0) return -1;
    _inner = nil;
    if (count) _i++;
    else if (left >= dt) return -1;  // it takes no time: once in a frame
    dt = left;
    if (ended(self)) return dt / rate;
  }
  return dt / rate;
}
@end
