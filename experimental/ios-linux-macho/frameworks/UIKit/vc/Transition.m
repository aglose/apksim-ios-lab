// One running transition between two controllers: what a custom animator gets as its context, and the coordinator that
// controllers animate alongside.
#import "UIKitCore_Private.h"
#import "VC_Private.h"

UITransitionContextViewControllerKey const UITransitionContextFromViewControllerKey =
                                               @"UITransitionContextFromViewController",
                                           UITransitionContextToViewControllerKey =
                                               @"UITransitionContextToViewController";
UITransitionContextViewKey const UITransitionContextFromViewKey = @"UITransitionContextFromView",
    UITransitionContextToViewKey = @"UITransitionContextToView";

@implementation ApxContainerView
- (void)layoutSubviews {
  [super layoutSubviews];
  [self._apxViewController _apxLayoutContainer];
}
@end

@implementation ApxTransition {
  NSMutableArray *_alongside, *_completions, *_changes;
  BOOL _done, _running, _cancelled, _scrubbed;
  CGFloat _percent;
  NSMutableArray<void (^)(void)> *_undo;  // what the alongside animations of an interactive transition changed
}
- (instancetype)init {
  if ((self = [super init])) {
    _alongside = [NSMutableArray array];
    _completions = [NSMutableArray array];
    _changes = [NSMutableArray array];
    _duration = 0.35;
    _style = UIModalPresentationNone;
  }
  return self;
}

- (void)_apxRunAlongside {
  NSArray *blocks = [_alongside copy];
  [_alongside removeAllObjects];
  for (void (^block)(id) in blocks) block(self);
}

- (void)run {
  _running = YES;
  BOOL animates = _animates && UIView.areAnimationsEnabled && _container.window;
  _animates = animates;
  if ((_animator || _interactor) && animates) {
    if (_animator) _duration = [_animator transitionDuration:self];
    // Callers add their alongside animations right after push or present returns: start on the next turn of the loop,
    // but the animator itself now, as it may set up views.
    if (_interactor) [_interactor startInteractiveTransition:self];
    else [_animator animateTransition:self];
    dispatch_async(dispatch_get_main_queue(), ^{
      if (self->_done) return;
      if (self->_scrubbed) {
        [self _apxScrubAlongside];
        return;
      }
      [UIView animateWithDuration:self->_duration animations:^{ [self _apxRunAlongside]; }];
    });
    return;
  }
  if (!animates) {
    if (_animations) _animations();
    // Still not at once: "completion" and viewDidAppear: come after the code that asked for the transition.
    dispatch_async(dispatch_get_main_queue(), ^{ [self completeTransition:YES]; });
    return;
  }
  if (_before) [UIView performWithoutAnimation:_before];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (self->_done) return;
    [UIView animateWithDuration:self->_duration delay:0
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
      if (self->_animations) self->_animations();
      [self _apxRunAlongside];
    } completion:^(BOOL finished) { [self completeTransition:YES]; }];
  });
}

- (void)follow {
  [_container layoutIfNeeded];
  if (!_alongside.count) {
    dispatch_async(dispatch_get_main_queue(), ^{ [self completeTransition:YES]; });
    return;
  }
  [UIView animateWithDuration:_duration animations:^{ [self _apxRunAlongside]; }
                   completion:^(BOOL finished) { [self completeTransition:YES]; }];
}
void (^apx_vc_screen_will_change(CGSize size, UITraitCollection *traits, UIInterfaceOrientation to))(void) {
  NSMutableArray<ApxTransition *> *all = [NSMutableArray array];
  CGRect screen = UIScreen.mainScreen.bounds;
  for (UIWindow *w in [ApxWindows copy]) {
    UITraitCollection *old = w.traitCollection;
    BOOL classes =
        traits.horizontalSizeClass != old.horizontalSizeClass || traits.verticalSizeClass != old.verticalSizeClass;
    if (!w.rootViewController.viewIfLoaded || !CGRectEqualToRect(w.frame, screen)) continue;
    if (!classes && CGSizeEqualToSize(size, screen.size) && to == ApxOrientation) continue;
    ApxTransition *t = [[ApxTransition alloc] init];
    t.container = w;
    t.animates = YES;
    if (to != ApxOrientation) { t.turnsFrom = ApxOrientation; t.turnsTo = to; }
    [all addObject:t];
    UIViewController *vc = w.rootViewController;
    if (classes) [vc willTransitionToTraitCollection:traits withTransitionCoordinator:t];
    [vc viewWillTransitionToSize:size withTransitionCoordinator:t];
    while ((vc = vc.presentedViewController)) {
      UIPresentationController *p = vc.presentationController;
      if (classes) [p willTransitionToTraitCollection:traits withTransitionCoordinator:t];
      [p viewWillTransitionToSize:size withTransitionCoordinator:t];
    }
  }
  return ^{ for (ApxTransition *t in all) [t follow]; };
}

- (BOOL)_apxStarting { return !_running && !_done; }
- (void)finishNow {
  if (_done || !_running) return;  // its parts are not all there: it would be over with nobody told
  if (_animations) [UIView performWithoutAnimation:_animations];
  [self completeTransition:YES];
}

// ---- Under a finger: the time of the container's layer stands still but for what _apxSeek: and _apxFlow: do ----

- (BOOL)_apxDone { return _done; }
// Animations that are added while time stands still begin at the time it shows: at the very start, then.
- (void)_apxAtStart:(void (^)(void))block {
  CALayer *l = _container.layer;
  double at = l.timeOffset;
  l.timeOffset = 0;
  block();
  [CATransaction flush];
  l.timeOffset = at;
}
- (void)_apxScrub {
  _scrubbed = YES;
  CALayer *l = _container.layer;
  l.speed = 0;
  l.beginTime = 0;
  if (_before) [UIView performWithoutAnimation:_before];
  [self _apxAtStart:^{
    if (self->_animator) {
      [self->_animator animateTransition:self];
      return;
    }
    [UIView animateWithDuration:self->_duration delay:0
                        options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionAllowUserInteraction
                     animations:self->_animations ?: ^{}
                     completion:^(BOOL finished) { [self completeTransition:!self->_cancelled]; }];
  }];
}
- (void)_apxScrubAlongside {
  // A transition that is cancelled takes back what it changed beside the two views, which are the animator's.
  _undo = [NSMutableArray array];
  NSMutableArray<UIView *> *views = [NSMutableArray arrayWithObject:_container];
  for (NSUInteger i = 0; i < views.count; i++) {
    UIView *v = views[i];
    if (v == _fromView || v == _toView || v == _from.viewIfLoaded || v == _to.viewIfLoaded) continue;
    if (i) {
      CGFloat alpha = v.alpha;
      CGPoint center = v.center;
      CGRect bounds = v.bounds;
      CGAffineTransform transform = v.transform;
      UIColor *color = v.backgroundColor;
      [_undo addObject:^{
        if (v.alpha != alpha) v.alpha = alpha;
        if (!CGPointEqualToPoint(v.center, center)) v.center = center;
        if (!CGRectEqualToRect(v.bounds, bounds)) v.bounds = bounds;
        if (!CGAffineTransformEqualToTransform(v.transform, transform)) v.transform = transform;
        if (v.backgroundColor != color && ![v.backgroundColor isEqual:color]) v.backgroundColor = color;
      }];
    }
    [views addObjectsFromArray:v.subviews];
  }
  [self _apxAtStart:^{
    [UIView animateWithDuration:self->_duration delay:0 options:UIViewAnimationOptionCurveLinear
                     animations:^{ [self _apxRunAlongside]; } completion:nil];
  }];
}
- (void)_apxSeek:(double)percent {
  // Not quite to the end, where the animations would be over with the finger still down.
  if (_scrubbed && !_done) _container.layer.timeOffset = MIN(percent, 0.999) * _duration;
}
- (void)_apxFlow:(double)speed {
  if (!_scrubbed || _done) return;
  CALayer *l = _container.layer;
  l.beginTime = [l.superlayer convertTime:CACurrentMediaTime() fromLayer:nil];
  l.speed = speed;
}
static void remove_animations(CALayer *l) {
  for (CALayer *s in [l.sublayers copy]) remove_animations(s);
  [l removeAllAnimations];
}
- (void)_apxRewound {
  if (_done) return;
  remove_animations(_container.layer);  // which ends them, and so the animator says that the transition is complete
}

- (void)completeTransition:(BOOL)completed {
  if (_done) return;
  _done = YES;
  _cancelled = !completed;
  if (_scrubbed) {
    CALayer *l = _container.layer;
    l.speed = 1;
    l.timeOffset = l.beginTime = 0;
    if (!completed) [UIView performWithoutAnimation:^{ for (void (^undo)(void) in self->_undo) undo(); }];
    _undo = nil;
  }
  [self _apxRunAlongside];
  if ([_animator respondsToSelector:@selector(animationEnded:)]) [_animator animationEnded:completed];
  void (^finished)(BOOL) = _finished;
  _finished = nil;
  if (finished) finished(completed);
  NSArray *blocks = [_completions copy];
  [_completions removeAllObjects];
  for (void (^block)(id) in blocks) block(self);
  _before = _animations = nil;
}

// ---- Context ----

- (UIView *)containerView { return _container; }
- (BOOL)isAnimated { return _animates; }
- (BOOL)isInteractive { return _interactor != nil && !_done; }
- (BOOL)transitionWasCancelled { return _cancelled; }
- (BOOL)isCancelled { return _cancelled; }
- (UIModalPresentationStyle)presentationStyle { return _style; }
- (NSTimeInterval)transitionDuration { return _animates ? _duration : 0; }
- (CGFloat)percentComplete { return _percent; }
- (void)updateInteractiveTransition:(CGFloat)percent { _percent = percent; }
- (void)_apxInteractionChanged {
  for (void (^block)(id) in [_changes copy]) block(self);
}
- (void)finishInteractiveTransition { [self _apxInteractionChanged]; }
- (void)cancelInteractiveTransition {
  _cancelled = YES;
  [self _apxInteractionChanged];
}
- (UIViewController *)viewControllerForKey:(UITransitionContextViewControllerKey)key {
  return [key isEqualToString:UITransitionContextFromViewControllerKey] ? _from
         : [key isEqualToString:UITransitionContextToViewControllerKey] ? _to : nil;
}
- (UIView *)viewForKey:(UITransitionContextViewKey)key {
  return [key isEqualToString:UITransitionContextFromViewKey] ? _fromView
         : [key isEqualToString:UITransitionContextToViewKey] ? _toView : nil;
}
- (CGRect)initialFrameForViewController:(UIViewController *)vc {
  return vc == _from ? _fromStart : vc == _to ? _toStart : CGRectZero;
}
- (CGRect)finalFrameForViewController:(UIViewController *)vc {
  return vc == _to ? _toEnd : vc == _from ? _fromEnd : CGRectZero;
}

// ---- Coordinator ----

- (BOOL)animateAlongsideTransition:(void (^)(id<UIViewControllerTransitionCoordinatorContext>))animation
                        completion:(void (^)(id<UIViewControllerTransitionCoordinatorContext>))completion {
  if (_done) return NO;
  if (animation) [_alongside addObject:[animation copy]];
  if (completion) [_completions addObject:[completion copy]];
  return YES;
}
- (BOOL)animateAlongsideTransitionInView:(UIView *)view
                               animation:(void (^)(id<UIViewControllerTransitionCoordinatorContext>))animation
                              completion:(void (^)(id<UIViewControllerTransitionCoordinatorContext>))completion {
  return [self animateAlongsideTransition:animation completion:completion];
}
- (void)notifyWhenInteractionChangesUsingBlock:(void (^)(id<UIViewControllerTransitionCoordinatorContext>))handler {
  if (handler) [_changes addObject:[handler copy]];
}
@end

// Drives the animations of the animator by the time of the container's layer, as iOS does.
@implementation UIPercentDrivenInteractiveTransition {
  ApxTransition *_context;
  CADisplayLink *_back;
  double _last;
}
- (instancetype)init {
  if ((self = [super init])) {
    _completionSpeed = 1;
    _wantsInteractiveStart = YES;
  }
  return self;
}
- (CGFloat)duration { return _context.transitionDuration; }
- (void)startInteractiveTransition:(id<UIViewControllerContextTransitioning>)context {
  _context = (ApxTransition *)context;
  _percentComplete = 0;
  if (!_wantsInteractiveStart) {
    ApxTransition *c = _context;
    _context = nil;
    c.interactor = nil;
    [c.animator animateTransition:c];
    return;
  }
  [_context _apxScrub];
}
- (void)updateInteractiveTransition:(CGFloat)percent {
  if (_back) return;
  _percentComplete = MAX(0, MIN(1, percent));
  [_context updateInteractiveTransition:_percentComplete];
  [_context _apxSeek:_percentComplete];
}
- (void)pauseInteractiveTransition {
  apx_gap("-[UIPercentDrivenInteractiveTransition pauseInteractiveTransition]: a running transition runs on");
}
- (void)finishInteractiveTransition {
  ApxTransition *c = _context;
  if (!c || _back) return;
  _context = nil;
  c.interactor = nil;
  [c finishInteractiveTransition];
  [c _apxFlow:_completionSpeed > 0 ? _completionSpeed : 1];
}
- (void)cancelInteractiveTransition {
  if (!_context || _back) return;
  _context.interactor = nil;
  [_context cancelInteractiveTransition];
  _last = CACurrentMediaTime();
  _back = [CADisplayLink displayLinkWithTarget:self selector:@selector(_apxBack:)];
  [_back addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)_apxBack:(CADisplayLink *)link {
  double now = CACurrentMediaTime(), d = MAX(_context.duration, 1e-3);
  _percentComplete -= (now - _last) / d * (_completionSpeed > 0 ? _completionSpeed : 1);
  _last = now;
  if (_percentComplete > 0 && !_context._apxDone) {
    [_context _apxSeek:_percentComplete];
    return;
  }
  _percentComplete = 0;
  ApxTransition *c = _context;
  _context = nil;
  [_back invalidate];
  _back = nil;
  [c _apxRewound];
}
@end
