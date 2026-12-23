#import "check.h"

static UIView *box(void) {
  UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
  v.backgroundColor = [UIColor redColor];
  [stage addSubview:v];
  spin(0.03);
  return v;
}
static CGFloat shownX(UIView *v) { return ((CALayer *)(v.layer.presentationLayer ?: v.layer)).position.x; }

static void blocks(void) {
  UIView *v = box();
  __block int done = -1;
  [UIView animateWithDuration:0.2 animations:^{ v.center = CGPointMake(250, 50); } completion:^(BOOL f) { done = f; }];
  CHECK(v.center.x == 250 && done == -1, "the model changes at once", "%g", v.center.x);
  spin(0.08);
  CHECK(shownX(v) > 50 && shownX(v) < 250, "on its way", "%g", shownX(v));
  CHECK(spinUntil(1, ^{ return (BOOL)(done >= 0); }) && done == 1, "completion", "%d", done);
  NEAR(shownX(v), 250, 0.01, "arrived");

  done = -1;
  [UIView animateWithDuration:0 animations:^{ v.alpha = 0.5; } completion:^(BOOL f) { done = f; }];
  spinUntil(0.3, ^{ return (BOOL)(done >= 0); });
  CHECK(done == 1 && v.layer.animationKeys.count == 0, "a duration of zero", "%d", done);
  done = -1;
  [UIView animateWithDuration:0.3 animations:^{} completion:^(BOOL f) { done = f; }];
  spin(0.1);
  CHECK(done == 1, "nothing to animate completes at once", "%d", done);

  done = -1;
  [UIView animateWithDuration:2 animations:^{ v.alpha = 0; } completion:^(BOOL f) { done = f; }];
  spin(0.05);
  [v.layer removeAllAnimations];
  spin(0.05);
  CHECK(done == 0, "removing the animations: finished is NO", "%d", done);
  v.alpha = 1;

  [UIView animateWithDuration:0.2 delay:0.2 options:0 animations:^{ v.center = CGPointMake(50, 50); } completion:nil];
  spin(0.1);
  NEAR(shownX(v), 250, 0.01, "a delay keeps the old look");
  spin(0.4);
  NEAR(shownX(v), 50, 0.01, "and then moves");

  [UIView animateWithDuration:0.2 animations:^{
    [UIView performWithoutAnimation:^{ v.center = CGPointMake(100, 100); }];
    CHECK([UIView areAnimationsEnabled], "areAnimationsEnabled", "NO");
  }];
  CHECK(v.layer.animationKeys.count == 0, "performWithoutAnimation:", "%lu", (unsigned long)v.layer.animationKeys.count);
  [UIView setAnimationsEnabled:NO];
  done = -1;
  [UIView animateWithDuration:3 animations:^{ v.alpha = 0.3; } completion:^(BOOL f) { done = f; }];
  CHECK(v.layer.animationKeys.count == 0, "setAnimationsEnabled:NO", "it animates");
  [UIView setAnimationsEnabled:YES];
  spin(0.05);
  CHECK(done == 1, "completion with animations off", "%d", done);
  v.alpha = 1;

  // Changing course: the second animation starts from where the first one is.
  [UIView animateWithDuration:0.4 animations:^{ v.center = CGPointMake(300, 100); }];
  spin(0.2);
  CGFloat x = shownX(v);
  [UIView animateWithDuration:0.4 animations:^{ v.center = CGPointMake(100, 100); }];
  spin(0.03);
  CHECK(fabs(shownX(v) - x) < 60, "changing course does not jump", "%g to %g", x, shownX(v));
  spin(0.6);
  NEAR(shownX(v), 100, 0.01, "it ends where it was sent last");

  UIView *inner = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
  inner.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  [v addSubview:inner];
  spin(0.03);
  [UIView animateWithDuration:0.2 animations:^{ v.bounds = CGRectMake(0, 0, 200, 100); }];
  CHECK(inner.layer.animationKeys.count > 0, "a subview resized by its parent animates too", "it does not");
  spin(0.3);

  __block int order = 0, first = 0, second = 0;
  [UIView animateWithDuration:0.1 animations:^{ v.alpha = 0.5; } completion:^(BOOL f) { first = ++order; }];
  [UIView animateWithDuration:0.2 animations:^{ inner.alpha = 0.5; } completion:^(BOOL f) { second = ++order; }];
  spinUntil(1, ^{ return (BOOL)(order == 2); });
  CHECK(first == 1 && second == 2, "completion order", "%d %d", first, second);
}

static void springs(void) {
  UIView *v = box();
  __block BOOL done = NO;
  __block CGFloat most = 0;
  [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.3 initialSpringVelocity:0 options:0
                   animations:^{ v.center = CGPointMake(150, 50); } completion:^(BOOL f) { done = YES; }];
  spinUntil(2, ^{ most = MAX(most, shownX(v)); return done; });
  CHECK(done && most > 155 && most < 250, "a loose spring overshoots", "%g", most);
  done = NO;
  most = 0;
  [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:1 initialSpringVelocity:0 options:0
                   animations:^{ v.center = CGPointMake(250, 50); } completion:^(BOOL f) { done = YES; }];
  spinUntil(2, ^{ most = MAX(most, shownX(v)); return done; });
  CHECK(done && most <= 250.5, "a stiff one does not", "%g", most);
  CASpringAnimation *s = [CASpringAnimation animationWithKeyPath:@"position"];
  CHECK(s.mass == 1 && s.stiffness == 100 && s.damping == 10 && s.initialVelocity == 0, "CASpringAnimation", "wrong");
  CHECK(s.settlingDuration > 1 && s.settlingDuration < 2, "settlingDuration", "%g", s.settlingDuration);
}

static void keyframes(void) {
  UIView *v = box();
  __block int done = -1;
  [UIView animateKeyframesWithDuration:0.4 delay:0 options:UIViewKeyframeAnimationOptionCalculationModeLinear animations:^{
    [UIView addKeyframeWithRelativeStartTime:0 relativeDuration:0.5 animations:^{ v.center = CGPointMake(250, 50); }];
    [UIView addKeyframeWithRelativeStartTime:0.5 relativeDuration:0.5 animations:^{ v.center = CGPointMake(50, 50); }];
  } completion:^(BOOL f) { done = f; }];
  __block CGFloat most = 0;
  spinUntil(2, ^{ most = MAX(most, shownX(v)); return (BOOL)(done >= 0); });
  CHECK(done == 1 && most > 180 && most <= 250, "keyframes go there and back", "%d %g", done, most);

  UIView *a = box(), *b = [[UIView alloc] initWithFrame:a.frame];
  done = -1;
  [UIView transitionFromView:a toView:b duration:0.1 options:UIViewAnimationOptionTransitionCrossDissolve
                  completion:^(BOOL f) { done = f; }];
  CHECK(b.superview == stage && !a.superview, "transitionFromView:toView:", "wrong");
  spinUntil(1, ^{ return (BOOL)(done >= 0); });
  CHECK(done == 1, "its completion", "%d", done);
  done = -1;
  __block BOOL ran = NO;
  [UIView transitionWithView:b duration:0.1 options:UIViewAnimationOptionTransitionFlipFromLeft animations:^{ ran = YES; }
                  completion:^(BOOL f) { done = f; }];
  CHECK(ran, "transitionWithView: runs its block at once", "no");
  spinUntil(1, ^{ return (BOOL)(done >= 0); });
  CHECK(done == 1, "completion of transitionWithView:", "%d", done);
}

static void animators(void) {
  UIView *v = box();
  UIViewPropertyAnimator *a =
      [[UIViewPropertyAnimator alloc] initWithDuration:0.2 curve:UIViewAnimationCurveLinear
                                            animations:^{ v.center = CGPointMake(250, 50); }];
  __block NSInteger end = -1;
  [a addCompletion:^(UIViewAnimatingPosition p) { end = p; }];
  CHECK(a.state == UIViewAnimatingStateInactive && !a.running && v.center.x == 50, "a new animator", "wrong");
  [a startAnimation];
  CHECK(a.state == UIViewAnimatingStateActive && a.running && v.center.x == 250, "startAnimation", "%ld", (long)a.state);
  spinUntil(1, ^{ return (BOOL)(end >= 0); });
  CHECK(end == UIViewAnimatingPositionEnd && a.state == UIViewAnimatingStateInactive, "it ends", "%ld %ld", (long)end,
        (long)a.state);

  a = [[UIViewPropertyAnimator alloc] initWithDuration:1 curve:UIViewAnimationCurveLinear
                                            animations:^{ v.center = CGPointMake(50, 50); }];
  a.fractionComplete = 0.5;
  CHECK(a.state == UIViewAnimatingStateActive && !a.running, "scrubbing makes it active", "%ld", (long)a.state);
  spin(0.05);
  NEAR(shownX(v), 150, 1, "half way");
  a.fractionComplete = 0.25;
  spin(0.03);
  NEAR(shownX(v), 200, 1, "a quarter of the way");
  end = -1;
  [a addCompletion:^(UIViewAnimatingPosition p) { end = p; }];
  a.reversed = YES;
  [a startAnimation];
  spinUntil(2, ^{ return (BOOL)(end >= 0); });
  CHECK(end == UIViewAnimatingPositionStart, "reversed, it ends at the start", "%ld", (long)end);
  NEAR(v.center.x, 250, 0.01, "and the model is back");

  a = [[UIViewPropertyAnimator alloc] initWithDuration:1 dampingRatio:1 animations:^{ v.center = CGPointMake(50, 50); }];
  end = -1;
  [a addCompletion:^(UIViewAnimatingPosition p) { end = p; }];
  [a startAnimation];
  spin(0.1);
  [a pauseAnimation];
  CGFloat x = shownX(v);
  spin(0.1);
  CHECK(!a.running && fabs(shownX(v) - x) < 0.5, "pauseAnimation", "%g %g", x, shownX(v));
  [a stopAnimation:NO];
  CHECK(a.state == UIViewAnimatingStateStopped, "stopAnimation:NO", "%ld", (long)a.state);
  [a finishAnimationAtPosition:UIViewAnimatingPositionCurrent];
  CHECK(end == UIViewAnimatingPositionCurrent && a.state == UIViewAnimatingStateInactive, "finishAnimationAtPosition:", "%ld",
        (long)end);
  CHECK(fabs(v.center.x - x) < 1, "it stays where it was", "%g %g", v.center.x, x);
}

@interface Ticker : NSObject
@property(nonatomic) int ticks;
@property(nonatomic) CFTimeInterval last;
@property(nonatomic) BOOL backwards;
@end
@implementation Ticker
- (void)tick:(CADisplayLink *)l {
  _ticks++;
  if (l.timestamp <= _last || l.targetTimestamp <= l.timestamp) _backwards = YES;
  _last = l.timestamp;
}
@end
static void links(void) {
  Ticker *t = [Ticker new], *slow = [Ticker new];
  CADisplayLink *l = [CADisplayLink displayLinkWithTarget:t selector:@selector(tick:)];
  CADisplayLink *s = [CADisplayLink displayLinkWithTarget:slow selector:@selector(tick:)];
  s.preferredFramesPerSecond = 15;
  [l addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  [s addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  spin(0.5);
  CHECK(t.ticks >= 15 && t.ticks <= 32 && !t.backwards, "CADisplayLink", "%d ticks", t.ticks);
  CHECK(slow.ticks >= 4 && slow.ticks <= 9, "preferredFramesPerSecond", "%d ticks", slow.ticks);
  l.paused = YES;
  int before = t.ticks;
  spin(0.1);
  CHECK(t.ticks == before, "paused", "%d", t.ticks - before);
  [l invalidate];
  [s invalidate];
  double a = CACurrentMediaTime();
  spin(0.05);
  CHECK(CACurrentMediaTime() - a >= 0.045, "CACurrentMediaTime", "%g", CACurrentMediaTime() - a);
}

void animations(void) {
  blocks();
  springs();
  keyframes();
  animators();
  links();
}
