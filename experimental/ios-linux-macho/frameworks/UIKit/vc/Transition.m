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
  BOOL _done, _running, _cancelled;
  CGFloat _percent;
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
  if (_animator && animates) {
    _duration = [_animator transitionDuration:self];
    // Callers add their alongside animations right after push or present returns: start on the next turn of the loop,
    // but the animator itself now, as it may set up views.
    if (_interactor) [_interactor startInteractiveTransition:self];
    else [_animator animateTransition:self];
    dispatch_async(dispatch_get_main_queue(), ^{
      if (self->_done) return;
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
    BOOL classes = traits.horizontalSizeClass != old.horizontalSizeClass || traits.verticalSizeClass != old.verticalSizeClass;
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

- (void)finishNow {
  if (_done) return;
  if (_animations) [UIView performWithoutAnimation:_animations];
  [self completeTransition:YES];
}

- (void)completeTransition:(BOOL)completed {
  if (_done) return;
  _done = YES;
  _cancelled = !completed;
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

// The finger does not scrub the animation: it runs from the start once the interaction finishes, and not at all when it
// is cancelled.
@implementation UIPercentDrivenInteractiveTransition {
  ApxTransition *_context;
}
- (instancetype)init {
  if ((self = [super init])) _completionSpeed = 1;
  return self;
}
- (CGFloat)duration { return _context.transitionDuration; }
- (void)startInteractiveTransition:(id<UIViewControllerContextTransitioning>)context {
  apx_gap("UIPercentDrivenInteractiveTransition: the transition runs when the interaction ends, not under the finger");
  _context = (ApxTransition *)context;
}
- (void)updateInteractiveTransition:(CGFloat)percent {
  _percentComplete = MAX(0, MIN(1, percent));
  [_context updateInteractiveTransition:_percentComplete];
}
- (void)finishInteractiveTransition {
  ApxTransition *c = _context;
  _context = nil;
  if (!c) return;
  c.interactor = nil;
  [c finishInteractiveTransition];
  [c.animator animateTransition:c];
}
- (void)cancelInteractiveTransition {
  ApxTransition *c = _context;
  _context = nil;
  if (!c) return;
  c.interactor = nil;
  [c cancelInteractiveTransition];
  [c completeTransition:NO];
}
@end
