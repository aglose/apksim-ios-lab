// Things that move by themselves towards what they want. UNDOCUMENTED: how strongly a goal pulls. Here each goal wishes a speed and a
// direction; the difference to those of now, within a quarter of a second, is its pull, and what is over the agent's limit is cut.
#import "GameplayKit_Private.h"

typedef vector_float2 V;
static double size(V v) { return hypot(v.x, v.y); }
static double dot(V a, V b) { return (double)a.x * b.x + (double)a.y * b.y; }
static V to(V v, double length) {
  double l = size(v);
  return l > 1e-9 ? (V){v.x * length / l, v.y * length / l} : (V){0, 0};
}

@implementation GKPath {
  NSData *_points;  // vector_float3
}
- (instancetype)initWithFloat3Points:(vector_float3 *)p count:(size_t)n radius:(float)r cyclical:(BOOL)c {
  if ((self = [super init])) _points = [NSData dataWithBytes:p length:n * sizeof *p], _radius = r, _cyclical = c;
  return self;
}
- (instancetype)initWithPoints:(vector_float2 *)p count:(size_t)n radius:(float)r cyclical:(BOOL)c {
  NSMutableData *d = [NSMutableData dataWithLength:n * sizeof(vector_float3)];
  for (size_t i = 0; i < n; i++) ((vector_float3 *)d.mutableBytes)[i] = (vector_float3){p[i].x, p[i].y, 0};
  return [self initWithFloat3Points:d.mutableBytes count:n radius:r cyclical:c];
}
- (instancetype)initWithGraphNodes:(NSArray<GKGraphNode *> *)nodes radius:(float)r {
  NSMutableData *d = [NSMutableData new];
  for (GKGraphNode *n in nodes) {
    vector_float3 p = {0, 0, 0};
    if ([n isKindOfClass:GKGraphNode2D.class]) p.x = ((GKGraphNode2D *)n).position.x, p.y = ((GKGraphNode2D *)n).position.y;
    else if ([n isKindOfClass:GKGraphNode3D.class]) p = ((GKGraphNode3D *)n).position;
    else if ([n isKindOfClass:GKGridGraphNode.class]) p.x = ((GKGridGraphNode *)n).gridPosition.x, p.y = ((GKGridGraphNode *)n).gridPosition.y;
    else continue;
    [d appendBytes:&p length:sizeof p];
  }
  return [self initWithFloat3Points:d.mutableBytes count:d.length / sizeof(vector_float3) radius:r cyclical:NO];
}
+ (instancetype)pathWithPoints:(vector_float2 *)p count:(size_t)n radius:(float)r cyclical:(BOOL)c { return [[self alloc] initWithPoints:p count:n radius:r cyclical:c]; }
+ (instancetype)pathWithFloat3Points:(vector_float3 *)p count:(size_t)n radius:(float)r cyclical:(BOOL)c { return [[self alloc] initWithFloat3Points:p count:n radius:r cyclical:c]; }
+ (instancetype)pathWithGraphNodes:(NSArray<GKGraphNode *> *)nodes radius:(float)r { return [[self alloc] initWithGraphNodes:nodes radius:r]; }
- (NSUInteger)numPoints { return _points.length / sizeof(vector_float3); }
- (vector_float3)float3AtIndex:(NSUInteger)i {
  if (i >= self.numPoints) [NSException raise:NSRangeException format:@"The path has %lu points", (unsigned long)self.numPoints];
  return ((const vector_float3 *)_points.bytes)[i];
}
- (vector_float2)float2AtIndex:(NSUInteger)i { return (vector_float2){[self float3AtIndex:i].x, [self float3AtIndex:i].y}; }
- (vector_float2)pointAtIndex:(NSUInteger)i { return [self float2AtIndex:i]; }
// The place on the path nearest to p, as a number of points from its beginning.
- (double)_apxNearest:(V)p at:(V *)where {
  NSUInteger n = self.numPoints, sides = n < 2 ? 0 : _cyclical ? n : n - 1;
  double least = INFINITY, best = 0;
  if (n == 1) *where = [self float2AtIndex:0];
  for (NSUInteger i = 0; i < sides; i++) {
    V a = [self float2AtIndex:i], b = [self float2AtIndex:(i + 1) % n], e = b - a;
    double l = dot(e, e), k = l > 0 ? MAX(0, MIN(1, dot(p - a, e) / l)) : 0;
    V q = {a.x + e.x * k, a.y + e.y * k};
    if (size(p - q) < least) least = size(p - q), best = i + k, *where = q;
  }
  return best;
}
@end

typedef NS_ENUM(NSInteger, ApxWish) { ApxSeek, ApxFlee, ApxSpeed, ApxWander, ApxAvoidAgents, ApxAvoidObstacles, ApxIntercept, ApxSeparate, ApxAlign, ApxCohere, ApxStay, ApxFollow };
@interface GKGoal ()
- (V)_apxPull:(GKAgent2D *)a in:(double)dt;
@end
@implementation GKGoal {
  ApxWish _kind;
  NSArray *_others;  // agents or obstacles
  GKPath *_path;
  double _amount, _time, _angle;
  BOOL _forward;
}
static id wish(Class class, ApxWish kind, NSArray *others, double amount, double time, double angle) {
  GKGoal *g = [class new];
  g->_kind = kind, g->_others = [others copy], g->_amount = amount, g->_time = time, g->_angle = angle;
  return g;
}
- (id)copyWithZone:(NSZone *)zone { return self; }  // it never changes, and is a key in dictionaries
+ (instancetype)goalToSeekAgent:(GKAgent *)a { return wish(self, ApxSeek, @[a], 0, 0, 0); }
+ (instancetype)goalToFleeAgent:(GKAgent *)a { return wish(self, ApxFlee, @[a], 0, 0, 0); }
+ (instancetype)goalToReachTargetSpeed:(float)s { return wish(self, ApxSpeed, nil, s, 0, 0); }
+ (instancetype)goalToWander:(float)s { return wish(self, ApxWander, nil, s, 0, 0); }
+ (instancetype)goalToAvoidAgents:(NSArray<GKAgent *> *)a maxPredictionTime:(NSTimeInterval)t { return wish(self, ApxAvoidAgents, a, 0, t, 0); }
+ (instancetype)goalToAvoidObstacles:(NSArray<GKObstacle *> *)o maxPredictionTime:(NSTimeInterval)t { return wish(self, ApxAvoidObstacles, o, 0, t, 0); }
+ (instancetype)goalToInterceptAgent:(GKAgent *)a maxPredictionTime:(NSTimeInterval)t { return wish(self, ApxIntercept, @[a], 0, t, 0); }
+ (instancetype)goalToSeparateFromAgents:(NSArray<GKAgent *> *)a maxDistance:(float)d maxAngle:(float)w { return wish(self, ApxSeparate, a, d, 0, w); }
+ (instancetype)goalToAlignWithAgents:(NSArray<GKAgent *> *)a maxDistance:(float)d maxAngle:(float)w { return wish(self, ApxAlign, a, d, 0, w); }
+ (instancetype)goalToCohereWithAgents:(NSArray<GKAgent *> *)a maxDistance:(float)d maxAngle:(float)w { return wish(self, ApxCohere, a, d, 0, w); }
+ (instancetype)goalToStayOnPath:(GKPath *)p maxPredictionTime:(NSTimeInterval)t { return [self _apxOn:p kind:ApxStay time:t forward:YES]; }
+ (instancetype)goalToFollowPath:(GKPath *)p maxPredictionTime:(NSTimeInterval)t forward:(BOOL)f { return [self _apxOn:p kind:ApxFollow time:t forward:f]; }
+ (instancetype)_apxOn:(GKPath *)p kind:(ApxWish)kind time:(double)t forward:(BOOL)f {
  GKGoal *g = wish(self, kind, nil, 0, t, 0);
  g->_path = p, g->_forward = f;
  return g;
}
// The others that are near enough and not too far to the side.
- (NSArray<GKAgent2D *> *)_apxNear:(GKAgent2D *)a {
  NSMutableArray *near = [NSMutableArray new];
  V ahead = {cosf(a.rotation), sinf(a.rotation)};
  for (GKAgent2D *b in _others) {
    if (b == a || ![b isKindOfClass:GKAgent2D.class]) continue;
    V d = b.position - a.position;
    if (size(d) > _amount || (size(d) > 0 && acos(MAX(-1, MIN(1, dot(d, ahead) / size(d)))) > _angle)) continue;
    [near addObject:b];
  }
  return near;
}
- (V)_apxPull:(GKAgent2D *)a in:(double)dt {
  V at = a.position, v = a.velocity, want = v;
  double most = a.maxSpeed;
  GKAgent2D *other = _kind == ApxSeek || _kind == ApxFlee || _kind == ApxIntercept ? _others.firstObject : nil;
  if (other && ![other isKindOfClass:GKAgent2D.class]) return (V){0, 0};
  switch (_kind) {
    case ApxSeek: want = to(other.position - at, most); break;
    case ApxFlee: want = to(at - other.position, most); break;
    case ApxIntercept: {
      V ov = other.velocity;
      double t = MIN(_time, most > 0 ? size(other.position - at) / most : 0);
      want = to((V){other.position.x + ov.x * t - at.x, other.position.y + ov.y * t - at.y}, most);
      break;
    }
    case ApxSpeed: want = size(v) > 1e-6 ? to(v, _amount) : (V){_amount * cosf(a.rotation), _amount * sinf(a.rotation)}; break;
    case ApxWander: {
      double way = a.rotation + (arc4random() / (double)UINT32_MAX * 2 - 1) * 1.5;
      want = (V){_amount * cos(way), _amount * sin(way)};
      break;
    }
    case ApxAvoidAgents: case ApxAvoidObstacles: {
      // The first one that it will be too near to, if all go on as now: away from it.
      double soonest = INFINITY;
      V out = {0, 0};
      for (id o in _others) {
        if (o == a) continue;
        for (int i = 0; i <= 10; i++) {
          double t = _time * i / 10, gap;
          V p = {at.x + v.x * t, at.y + v.y * t}, away = {0, 0};
          if (_kind == ApxAvoidAgents) {
            if (![o isKindOfClass:GKAgent2D.class]) break;
            GKAgent2D *b = o;
            V d = p - b.position - b.velocity * (float)t;
            gap = size(d) - b.radius, away = to(d, 1);
          } else gap = [(GKObstacle *)o _apxGapFrom:p away:&away];
          if (gap >= a.radius) continue;
          if (t < soonest) {
            soonest = t, out = away;
            V side = {-v.y, v.x};  // straight ahead: to the side
            if (fabs(dot(to(out, 1), to(v, 1))) > 0.9 && size(v) > 0) out = out + to(side, 1);
          }
          break;
        }
      }
      if (soonest == INFINITY) return (V){0, 0};
      want = to(out, most);
      break;
    }
    case ApxSeparate: case ApxAlign: case ApxCohere: {
      NSArray<GKAgent2D *> *near = [self _apxNear:a];
      if (!near.count) return (V){0, 0};
      V sum = {0, 0};
      for (GKAgent2D *b in near) {
        V d = at - b.position;
        if (_kind == ApxSeparate) sum = sum + to(d, 1 / MAX(size(d), 1e-3));
        else sum = sum + (_kind == ApxAlign ? b.velocity : b.position);
      }
      V middle = {sum.x / near.count, sum.y / near.count};
      want = _kind == ApxSeparate ? to(sum, most) : _kind == ApxAlign ? middle : to(middle - at, most);
      break;
    }
    case ApxStay: case ApxFollow: {
      NSUInteger n = _path.numPoints;
      if (!n) return (V){0, 0};
      V ahead = {at.x + v.x * _time, at.y + v.y * _time}, on = {0, 0};
      double place = [_path _apxNearest:_kind == ApxStay ? ahead : at at:&on];
      if (_kind == ApxStay) {
        if (size(ahead - on) <= _path.radius) return (V){0, 0};
        want = to(on - at, most);
        break;
      }
      // To the next point; it counts as reached within the radius.
      long next = _forward ? (long)floor(place + 1e-6) + 1 : (long)ceil(place - 1e-6) - 1;
      for (int i = 0; i < 2; i++) {
        long k = _path.cyclical ? (next % (long)n + (long)n) % (long)n : MAX(0, MIN((long)n - 1, next));
        V goal = [_path float2AtIndex:k];
        BOOL last = !_path.cyclical && (k == (_forward ? (long)n - 1 : 0));
        double far = size(goal - at);
        want = to(goal - at, last && _time > 0 ? MIN(most, far / _time) : most);  // slower where it ends
        if (far > MAX(_path.radius, 1e-3) || last) break;
        next += _forward ? 1 : -1;
      }
      break;
    }
  }
  return (V){(want.x - v.x) * 4, (want.y - v.y) * 4};
}
@end

@interface GKBehavior ()
- (V)_apxPull:(GKAgent2D *)a in:(double)dt;
@end
@implementation GKBehavior {
 @package
  NSMutableArray *_goals;  // or behaviors
  NSMutableArray<NSNumber *> *_weights;
}
- (instancetype)init {
  if ((self = [super init])) _goals = [NSMutableArray new], _weights = [NSMutableArray new];
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  GKBehavior *b = [self.class new];
  [b->_goals addObjectsFromArray:_goals], [b->_weights addObjectsFromArray:_weights];
  return b;
}
static id behave(Class class, NSArray *goals, NSArray<NSNumber *> *weights) {
  GKBehavior *b = [class new];
  for (NSUInteger i = 0; i < goals.count; i++) [b _apxSet:weights ? (i < weights.count ? weights[i] : @0) : @1 for:goals[i]];
  return b;
}
+ (instancetype)behaviorWithGoal:(GKGoal *)g weight:(float)w { return behave(self, @[g], @[@(w)]); }
+ (instancetype)behaviorWithGoals:(NSArray<GKGoal *> *)g { return behave(self, g, nil); }
+ (instancetype)behaviorWithGoals:(NSArray<GKGoal *> *)g andWeights:(NSArray<NSNumber *> *)w { return behave(self, g, w); }
+ (instancetype)behaviorWithWeightedGoals:(NSDictionary<GKGoal *, NSNumber *> *)g { return behave(self, g.allKeys, [g objectsForKeys:g.allKeys notFoundMarker:@0]); }
- (void)_apxSet:(NSNumber *)w for:(id)goal {
  NSUInteger i = [_goals indexOfObjectIdenticalTo:goal];
  if (i != NSNotFound) _weights[i] = w;
  else if (goal) [_goals addObject:goal], [_weights addObject:w];
}
- (NSNumber *)_apxWeight:(id)goal {
  NSUInteger i = [_goals indexOfObjectIdenticalTo:goal];
  return i == NSNotFound ? nil : _weights[i];
}
- (void)_apxDrop:(id)goal {
  NSUInteger i = [_goals indexOfObjectIdenticalTo:goal];
  if (i != NSNotFound) [_goals removeObjectAtIndex:i], [_weights removeObjectAtIndex:i];
}
- (void)setWeight:(float)w forGoal:(GKGoal *)g { [self _apxSet:@(w) for:g]; }
- (float)weightForGoal:(GKGoal *)g { return [self _apxWeight:g].floatValue; }
- (void)removeGoal:(GKGoal *)g { [self _apxDrop:g]; }
- (void)removeAllGoals { [_goals removeAllObjects], [_weights removeAllObjects]; }
- (NSInteger)goalCount { return _goals.count; }
- (NSNumber *)objectForKeyedSubscript:(id)g { return [self _apxWeight:g]; }
- (void)setObject:(NSNumber *)w forKeyedSubscript:(id)g { w ? [self _apxSet:w for:g] : [self _apxDrop:g]; }
- (id)objectAtIndexedSubscript:(NSUInteger)i { return _goals[i]; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(__unsafe_unretained id *)o count:(NSUInteger)n { return [_goals countByEnumeratingWithState:s objects:o count:n]; }
- (V)_apxPull:(GKAgent2D *)a in:(double)dt {
  V all = {0, 0};
  for (NSUInteger i = 0; i < _goals.count; i++) all = all + [_goals[i] _apxPull:a in:dt] * _weights[i].floatValue;
  return all;
}
@end
@implementation GKCompositeBehavior
+ (instancetype)behaviorWithBehaviors:(NSArray<GKBehavior *> *)b { return behave(self, b, nil); }
+ (instancetype)behaviorWithBehaviors:(NSArray<GKBehavior *> *)b andWeights:(NSArray<NSNumber *> *)w { return behave(self, b, w); }
- (void)setWeight:(float)w forBehavior:(GKBehavior *)b { [self _apxSet:@(w) for:b]; }
- (float)weightForBehavior:(GKBehavior *)b { return [self _apxWeight:b].floatValue; }
- (void)removeBehavior:(GKBehavior *)b { [self _apxDrop:b]; }
- (void)removeAllBehaviors { [self removeAllGoals]; }
- (NSInteger)behaviorCount { return self.goalCount; }
@end

@implementation GKAgent
- (instancetype)init {  // UNDOCUMENTED: the first values
  if ((self = [super init])) _mass = _maxSpeed = _maxAcceleration = 1, _radius = 0.5;
  return self;
}
@end
@implementation GKAgent2D {
  V _velocity;
}
- (V)velocity { return _velocity; }
- (float)speed { return size(_velocity); }
- (void)setSpeed:(float)s { _velocity = (V){s * cosf(_rotation), s * sinf(_rotation)}; }
- (void)updateWithDeltaTime:(NSTimeInterval)dt {
  id<GKAgentDelegate> d = self.delegate;
  if ([d respondsToSelector:@selector(agentWillUpdate:)]) [d agentWillUpdate:self];
  if (self.behavior && dt > 0) {
    V a = [self.behavior _apxPull:self in:dt] * (1 / MAX(1e-6f, self.mass));
    if (size(a) > self.maxAcceleration) a = to(a, self.maxAcceleration);
    if (isfinite(a.x) && isfinite(a.y)) _velocity = _velocity + a * (float)dt;
    if (size(_velocity) > self.maxSpeed) _velocity = to(_velocity, self.maxSpeed);
    _position = _position + _velocity * (float)dt;
    if (size(_velocity) > 1e-4) _rotation = atan2f(_velocity.y, _velocity.x);
  }
  if ([d respondsToSelector:@selector(agentDidUpdate:)]) [d agentDidUpdate:self];
}
@end
