// Views that come back after a presentation, flags of what was called off, pages and their dots, windows that hide,
// children beside a container's own, callbacks that change what is shown.
#import "check.h"
#import <objc/runtime.h>

static UIUserInterfaceStyle style_of(UIViewController *vc) { return vc.view.traitCollection.userInterfaceStyle; }

static void present(UIViewController *from, UIViewController *vc, UIModalPresentationStyle style, BOOL animated) {
  __block BOOL done = NO;
  vc.modalPresentationStyle = style;
  [from presentViewController:vc animated:animated completion:^{ done = YES; }];
  CHECK(until(^{ return done; }), "a presentation ends", "%s", vc.title.UTF8String);
}
static void dismiss(UIViewController *presenter, BOOL animated) {
  __block BOOL done = NO;
  [presenter dismissViewControllerAnimated:animated completion:^{ done = YES; }];
  CHECK(until(^{ return done; }), "a dismissal ends", "%s", presenter.title.UTF8String);
}
static Page *root(UIWindow *w, NSString *name) {
  Page *p = [Page named:name];
  w.rootViewController = p;
  NSString *there = [name stringByAppendingString:@".+did"];
  until(^{ return [heard containsObject:there]; });
  take();
  return p;
}
static void turn(UIWindow *w, UIInterfaceOrientationMask to, BOOL wide) {
  [w.windowScene requestGeometryUpdateWithPreferences:[[UIWindowSceneGeometryPreferencesIOS alloc]
                                                          initWithInterfaceOrientations:to]
                                         errorHandler:nil];
  CHECK(until(^{ return (BOOL)((w.bounds.size.width > w.bounds.size.height) == wide); }), "the screen turns", "no");
  spin(0.4);
}

// What covers all of a controller takes its view out of the window, and puts it back where it was.
static void returning(UIWindow *w) {
  Page *r = root(w, @"R"), *s = [Page named:@"S"], *full = [Page named:@"F"];
  NSUInteger before = w.subviews.count;
  present(r, s, UIModalPresentationPageSheet, NO);
  UIView *room = s.view.superview;
  NSUInteger at = [room.subviews indexOfObject:s.view];
  CGRect frame = s.view.frame;
  present(s, full, UIModalPresentationFullScreen, NO);
  CHECK(!s.view.window && r.view.window, "a full screen takes the sheet away", "no");
  dismiss(s, NO);
  CHECK(s.view.superview == room && [room.subviews indexOfObject:s.view] == at, "a sheet is back in its container",
        "it is in %s", s.view.superview.description.UTF8String);
  FRAME(s.view, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height, "with its frame");
  CHECK(CGRectGetMinY(frame) > 0, "which leaves room at the top", "%g", CGRectGetMinY(frame));

  // A sheet has all of a screen on its side, and is a sheet again when that turns back.
  present(s, full, UIModalPresentationFullScreen, NO);
  turn(w, UIInterfaceOrientationMaskLandscapeRight, YES);
  dismiss(s, NO);
  FRAME(s.view, 0, 0, room.bounds.size.width, room.bounds.size.height, "back on a screen that has turned");
  turn(w, UIInterfaceOrientationMaskPortrait, NO);
  [w layoutIfNeeded];
  FRAME(s.view, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height, "and turned back");

  Page *upper = [Page named:@"U"];
  present(s, upper, UIModalPresentationPageSheet, NO);
  present(upper, full, UIModalPresentationFullScreen, NO);
  dismiss(upper, NO);
  CHECK(upper.view.superview != room && upper.view.superview != w && s.view.superview == room, "a sheet over a sheet",
        "no");
  FRAME(upper.view, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height, "has its frame back too");

  // All at once: nothing of them stays.
  take();
  present(upper, full, UIModalPresentationFullScreen, NO);
  dismiss(r, NO);
  CHECK(!s.view.superview && !upper.view.superview && !full.view.superview && w.subviews.count == before,
        "all gone together", "%lu views in the window", (unsigned long)w.subviews.count);
  take();
  present(r, s, UIModalPresentationPageSheet, NO);
  SAME(take(), @"S.+will S.+did", "the sheet once more");
  FRAME(s.view, frame.origin.x, frame.origin.y, frame.size.width, frame.size.height, "in its place");
  dismiss(r, NO);

  // In the context of a child that constraints hold in its place, between other views.
  Page *c = [Page named:@"C"], *over = [Page named:@"O"];
  UIView *under = [UIView new], *above = [UIView new];
  UIView *box = [[UIView alloc] initWithFrame:CGRectMake(20, 60, 300, 400)];
  box.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  [r.view addSubview:box];
  [r addChildViewController:c];
  for (UIView *v in @[ under, c.view, above ]) [box addSubview:v];
  c.view.translatesAutoresizingMaskIntoConstraints = NO;
  NSLayoutConstraint *height = [c.view.heightAnchor constraintEqualToConstant:200];
  height.priority = UILayoutPriorityDefaultHigh;
  [NSLayoutConstraint activateConstraints:@[
    [c.view.topAnchor constraintEqualToAnchor:box.topAnchor constant:30],
    [c.view.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:10],
    [c.view.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10],
    height,
  ]];
  [c didMoveToParentViewController:r];
  c.definesPresentationContext = YES;
  spin(0.1);
  FRAME(c.view, 10, 30, 280, 200, "a child in a box");
  take();
  present(c, over, UIModalPresentationCurrentContext, NO);
  CGRect covers = [over.view convertRect:over.view.bounds toView:box];
  CHECK(!c.view.window && CGRectEqualToRect(covers, CGRectMake(10, 30, 280, 200)), "is covered by what it presents",
        "%g %g %g %g", covers.origin.x, covers.origin.y, covers.size.width, covers.size.height);
  dismiss(c, NO);
  SAME(take(), @"O.load C.-will O.+will O.+did C.-did O.-will C.+will C.+did O.-did", "in its context only");
  CHECK(c.view.superview == box && [box.subviews indexOfObject:c.view] == 1, "and is back between its neighbours",
        "%lu", (unsigned long)[box.subviews indexOfObject:c.view]);
  [w layoutIfNeeded];
  FRAME(c.view, 10, 30, 280, 200, "where its constraints put it");
  present(c, over, UIModalPresentationCurrentContext, NO);
  box.frame = CGRectMake(20, 60, 340, 400);
  dismiss(c, NO);
  [w layoutIfNeeded];
  FRAME(c.view, 10, 30, 320, 200, "also when the box has grown");
  // A neighbour that it is as high as goes away meanwhile, and the constraint with it.
  __weak UIView *banner;
  @autoreleasepool {
    UIView *strip = [[UIView alloc] initWithFrame:CGRectMake(0, 350, 340, 50)];
    banner = strip;
    [box addSubview:strip];
    [c.view.heightAnchor constraintEqualToAnchor:strip.heightAnchor].active = YES;
    [w layoutIfNeeded];
    FRAME(c.view, 10, 30, 320, 50, "as high as a banner");
    present(c, over, UIModalPresentationCurrentContext, NO);
    [strip removeFromSuperview];
  }
  CHECK(!banner, "the banner is gone", "it is not");
  dismiss(c, NO);
  [w layoutIfNeeded];
  FRAME(c.view, 10, 30, 320, 200, "without the banner");

  // A controller that has no parent, whose view the app put somewhere.
  Page *loose = [Page named:@"L"];
  loose.view.frame = CGRectMake(5, 240, 100, 50);
  loose.view.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  [box insertSubview:loose.view atIndex:0];
  spin(0.1);
  present(loose, full, UIModalPresentationFullScreen, NO);
  box.frame = CGRectMake(20, 60, 300, 400);
  dismiss(loose, NO);
  CHECK(loose.view.superview == box && [box.subviews indexOfObject:loose.view] == 0, "a controller without a parent",
        "it is in %s", loose.view.superview.description.UTF8String);
  FRAME(loose.view, 5, 240, 60, 50, "has followed the box");

  // Another root has the window: the old one stays away.
  Page *late = [Page named:@"N"];
  present(r, full, UIModalPresentationFullScreen, NO);
  w.rootViewController = late;
  dismiss(r, NO);
  CHECK(!r.view.window && late.view.window == w, "a root that was replaced does not come back", "it does");
  w.rootViewController = r;
  present(r, full, UIModalPresentationFullScreen, NO);
  w.rootViewController = late;
  w.rootViewController = r;
  dismiss(r, NO);
  CHECK(r.view.superview == w && !late.view.window, "until it is the root again", "no");
  take();
}

// Moves the views itself, as animators do; the interactor calls it off half way when asked to.
@interface Mover : NSObject <UIViewControllerAnimatedTransitioning, UIViewControllerTransitioningDelegate,
                             UINavigationControllerDelegate>
@property(nonatomic) BOOL callsOff;
@property(nonatomic) UINavigationControllerOperation operation;  // what it was last asked for
@property(nonatomic, strong) UIPercentDrivenInteractiveTransition *finger;
@end
@implementation Mover
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)context { return 0.1; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)context {
  UIView *room = context.containerView, *from = [context viewForKey:UITransitionContextFromViewKey],
         *to = [context viewForKey:UITransitionContextToViewKey];
  if (from) [room addSubview:from];
  if (to) [room addSubview:to];
  to.alpha = 0;
  [UIView animateWithDuration:0.1 animations:^{ to.alpha = 1; } completion:^(BOOL finished) {
    to.alpha = 1;
    [context completeTransition:!context.transitionWasCancelled];
  }];
}
- (id<UIViewControllerInteractiveTransitioning>)start {
  if (!_callsOff) return nil;
  UIPercentDrivenInteractiveTransition *finger = _finger = [UIPercentDrivenInteractiveTransition new];
  dispatch_async(dispatch_get_main_queue(), ^{
    [finger updateInteractiveTransition:0.4];
    [finger cancelInteractiveTransition];
  });
  return finger;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)vc
                                                                  presentingController:(UIViewController *)presenter
                                                                      sourceController:(UIViewController *)source {
  return self;
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)vc {
  return self;
}
- (id<UIViewControllerInteractiveTransitioning>)interactionControllerForPresentation:(id)animator {
  return [self start];
}
- (id<UIViewControllerInteractiveTransitioning>)interactionControllerForDismissal:(id)animator { return [self start]; }
- (id<UIViewControllerAnimatedTransitioning>)navigationController:(UINavigationController *)n
                                  animationControllerForOperation:(UINavigationControllerOperation)operation
                                               fromViewController:(UIViewController *)from
                                                 toViewController:(UIViewController *)to {
  _operation = operation;
  return self;
}
- (id<UIViewControllerInteractiveTransitioning>)navigationController:(UINavigationController *)n
                         interactionControllerForAnimationController:(id)animator {
  return [self start];
}
@end

// Writes down with each callback what the controller says about where it comes from or goes to.
@interface Flagged : Page
@end
@implementation Flagged
- (void)say:(NSString *)what {
  NSMutableString *flags = [NSMutableString string];
  if (self.isMovingToParentViewController) [flags appendString:@"to"];
  if (self.isMovingFromParentViewController) [flags appendString:@"from"];
  if (self.isBeingPresented) [flags appendString:@"up"];
  if (self.isBeingDismissed) [flags appendString:@"down"];
  [super say:flags.length ? [NSString stringWithFormat:@"%@(%@)", what, flags] : what];
}
@end

static void calledOff(UIWindow *w) {
  Page *r = [Page named:@"R"];
  Flagged *f = [Flagged named:@"F"];
  (void)f.view;
  Mover *mover = [Mover new];
  UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:r];
  w.rootViewController = n;
  until(^{ return [heard containsObject:@"R.+did"]; });
  n.delegate = mover;
  take();

  // A push that is called off, then one that is not.
  mover.callsOff = YES;
  [n pushViewController:f animated:YES];
  CHECK(until(^{ return [heard containsObject:@"R.+did"]; }), "a cancelled push ends", "%s", take().UTF8String);
  spin(0.05);
  CHECK(n.topViewController == r && !f.parentViewController, "with the old screen", "no");
  CHECK(!f.isMovingToParentViewController, "a controller that was not pushed comes from nowhere", "it moves");
  take();
  mover.callsOff = NO;
  [n pushViewController:f animated:YES];
  until(^{ return [heard containsObject:@"F.didMove"]; });
  SAME(take(), @"F.willMove R.-will F.+will(to) R.-did F.+did(to) F.didMove", "a push");

  mover.callsOff = YES;
  [n popViewControllerAnimated:YES];
  CHECK(until(^{ return [heard containsObject:@"F.+did"]; }), "a cancelled pop ends", "%s", take().UTF8String);
  spin(0.05);
  SAME(take(), @"F.willLeave F.-will(from) R.+will R.-will F.+will R.-did F.+did", "a cancelled pop");
  CHECK(n.topViewController == f && f.view.window && !f.isMovingFromParentViewController, "leaves the top where it is",
        "it moves");
  mover.callsOff = NO;
  Page *cover = [Page named:@"M"];
  present(n, cover, UIModalPresentationFullScreen, NO);
  dismiss(n, NO);
  SAME(take(), @"M.load F.-will M.+will M.+did F.-did M.-will F.+will F.+did M.-did", "a screen over it says so");
  // On its way out, and put back before it is gone.
  [n popViewControllerAnimated:YES];
  [w layoutIfNeeded];
  n.viewControllers = @[ r, f ];
  until(^{ return [heard containsObject:@"F.didMove"]; });
  spin(0.05);
  CHECK(n.topViewController == f && f.view.window && !f.isMovingFromParentViewController, "a pop that is taken back",
        "it moves");
  take();
  [n popViewControllerAnimated:YES];
  until(^{ return [heard containsObject:@"F.didLeave"]; });
  SAME(take(), @"F.willLeave F.-will(from) R.+will F.-did(from) R.+did F.didLeave", "a pop");
  n.delegate = nil;
  // Nothing is left while one is on its way in, and then there is something again.
  [n pushViewController:f animated:YES];
  [w layoutIfNeeded];
  n.viewControllers = @[];
  [w layoutIfNeeded];
  spin(0.05);
  CHECK(!n.topViewController && !f.view.window && !r.view.window && !f.parentViewController, "a stack without any", "%s",
        n.viewControllers.description.UTF8String);
  n.viewControllers = @[ r ];
  [w layoutIfNeeded];
  spin(0.05);
  CHECK(n.topViewController == r && r.view.window && !f.view.window, "and with one again", "%s",
        n.viewControllers.description.UTF8String);
  take();

  // The lower of two screens goes while the upper one is on its way out.
  r = root(w, @"R");
  Page *lower = [Page named:@"L"], *upper = [Page named:@"U"];
  present(r, lower, UIModalPresentationPageSheet, NO);
  present(lower, upper, UIModalPresentationPageSheet, NO);
  [lower dismissViewControllerAnimated:YES completion:nil];
  dismiss(r, NO);
  CHECK(!r.presentedViewController && !lower.presentedViewController && !lower.view.window && !upper.view.window,
        "both are gone", "%s", r.presentedViewController.description.UTF8String);
  take();

  // Presentations: called off on the way up and on the way down. The presenter's view comes out of the animator's.
  r = root(w, @"R");
  UIView *beside = [UIView new];
  beside.userInteractionEnabled = NO;
  [w addSubview:beside];
  f = [Flagged named:@"F"];
  f.transitioningDelegate = mover;
  f.modalPresentationStyle = UIModalPresentationFullScreen;
  mover.callsOff = YES;
  [r presentViewController:f animated:YES completion:nil];
  UIPresentationController *before = f.presentationController;
  CHECK(until(^{ return [heard containsObject:@"R.+did"]; }), "a cancelled presentation ends", "%s", take().UTF8String);
  SAME(take(), @"F.load(up) R.-will F.+will(up) F.-will F.-did R.+will R.+did", "a cancelled presentation");
  CHECK(!r.presentedViewController && !f.isBeingPresented && !before.containerView, "leaves nothing", "it does");
  CHECK(r.view.superview == w && r.view.window == w && w.subviews.lastObject == beside, "the presenter's view is back",
        "%s", w.subviews.description.UTF8String);
  mover.callsOff = NO;
  present(r, f, UIModalPresentationFullScreen, YES);
  SAME(take(), @"R.-will F.+will(up) F.+did(up) R.-did", "a presentation");
  mover.callsOff = YES;
  [r dismissViewControllerAnimated:YES completion:nil];
  CHECK(until(^{ return [heard containsObject:@"R.-did"]; }), "a cancelled dismissal ends", "%s", take().UTF8String);
  SAME(take(), @"F.-will(down) R.+will F.+will F.+did R.-will R.-did", "a cancelled dismissal");
  CHECK(r.presentedViewController == f && f.view.window && !r.view.window && !f.isBeingDismissed, "leaves it there",
        "no");
  mover.callsOff = NO;
  dismiss(r, YES);
  SAME(take(), @"F.-will(down) R.+will R.+did F.-did(down)", "a dismissal");
  CHECK(r.view.superview == w && CGRectEqualToRect(r.view.frame, w.bounds) && w.subviews.lastObject == beside,
        "the presenter's view is back from the animator's container", "it is in %s",
        r.view.superview.description.UTF8String);
  [beside removeFromSuperview];
  // Of several that go together the top one is what the user sees leave.
  Page *s = [Page named:@"S"];
  f = [Flagged named:@"F"];
  present(r, s, UIModalPresentationPageSheet, NO);
  present(s, f, UIModalPresentationPageSheet, NO);
  take();
  dismiss(r, NO);
  SAME(take(), @"F.-will(down) F.-did(down) S.-will S.-did", "a dismissal of two");
}

// A data source that counts how often it is asked.
@interface Album : NSObject <UIPageViewControllerDataSource>
@property(nonatomic, strong) NSArray<UIViewController *> *pages;
@property(nonatomic) NSInteger index, count;
@property(nonatomic) int asked;
@end
@implementation Album
- (UIViewController *)at:(NSInteger)i { return i >= 0 && i < (NSInteger)_pages.count ? _pages[(NSUInteger)i] : nil; }
- (UIViewController *)pageViewController:(UIPageViewController *)p
      viewControllerBeforeViewController:(UIViewController *)vc {
  return [self at:(NSInteger)[_pages indexOfObject:vc] - 1];
}
- (UIViewController *)pageViewController:(UIPageViewController *)p
       viewControllerAfterViewController:(UIViewController *)vc {
  _asked++;
  return [self at:(NSInteger)[_pages indexOfObject:vc] + 1];
}
- (NSInteger)presentationCountForPageViewController:(UIPageViewController *)p { return _count; }
- (NSInteger)presentationIndexForPageViewController:(UIPageViewController *)p { return _index; }
@end
static UIPageControl *dots_of(UIPageViewController *p) {
  for (UIView *v in p.view.subviews)
    if ([v isKindOfClass:[UIPageControl class]]) return (UIPageControl *)v;
  return nil;
}
static void pages(UIWindow *w) {
  Album *album = [Album new];
  album.pages = @[ [UIViewController new], [UIViewController new], [UIViewController new], [UIViewController new] ];
  album.count = 4;
  UIPageViewController *p =
      [[UIPageViewController alloc] initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll
                                      navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                                                    options:nil];
  p.dataSource = album;
  void (^set)(int) = ^(int i) {
    [p setViewControllers:@[ album.pages[i] ] direction:UIPageViewControllerNavigationDirectionForward animated:NO
               completion:nil];
    spin(0.05);
  };
  set(0);
  w.rootViewController = p;
  until(^{ return (BOOL)(dots_of(p) != nil); });
  spin(0.05);
  UIPageControl *dots = dots_of(p);
  CHECK(dots.numberOfPages == 4 && dots.currentPage == 0, "dots", "%ld of %ld", (long)dots.currentPage,
        (long)dots.numberOfPages);
  album.index = 2;
  album.count = 5;
  set(2);
  CHECK(dots.numberOfPages == 5 && dots.currentPage == 2, "the data source says anew when the page is set",
        "%ld of %ld", (long)dots.currentPage, (long)dots.numberOfPages);
  int asked = album.asked;
  set(2);
  CHECK(album.asked > asked, "the same page again: its neighbours are asked for again", "no");

  // An index that never changes says where it starts. A tap moves the control, which then tells the page controller.
  album.index = 0;
  album.count = 4;
  set(0);
  void (^tap)(int) = ^(int step) {
    dots.currentPage += step;
    [dots sendActionsForControlEvents:UIControlEventValueChanged];
    UIViewController *now = p.viewControllers[0];
    until(^{ return (BOOL)(p.childViewControllers.count == 1 && now.view.window); });
    spin(0.05);
  };
  int steps[] = {1, 1, -1, 1, 1, -1, -1, -1}, want[] = {1, 2, 1, 2, 3, 2, 1, 0};
  for (int i = 0; i < 8; i++) {
    tap(steps[i]);
    CHECK(p.viewControllers[0] == album.pages[want[i]] && dots.currentPage == want[i], "a tap beside the dot",
          "step %d: page %lu, dot %ld", i, (unsigned long)[album.pages indexOfObject:p.viewControllers[0]],
          (long)dots.currentPage);
  }
  album.count = 6;
  set(3);
  dots.currentPage = 3;
  tap(1);
  CHECK(p.viewControllers[0] == album.pages[3] && dots.currentPage == 0, "no page there: the dot stays", "%ld",
        (long)dots.currentPage);
  p.dataSource = nil;
  [w layoutIfNeeded];
  CHECK(!dots_of(p), "no data source, no dots", "they stay");
}

static void styles(UIWindow *w) {
  Page *p = [Page named:@"P"];
  p.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  CHECK(!p.viewLoaded && p.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark,
        "a style loads no view", "it does");
  CHECK(style_of(p) == UIUserInterfaceStyleDark, "the view has it from the start", "%ld", (long)style_of(p));
  UIView *other = [UIView new], *inner = [UIView new];
  [other addSubview:inner];
  p.view = other;
  CHECK(inner.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark, "and a view that is set", "no");
  w.rootViewController = p;
  until(^{ return [heard containsObject:@"P.+did"]; });
  __block int told = 0;
  [inner registerForTraitChanges:@[ UITraitUserInterfaceStyle.class ]
                     withHandler:^(id<UITraitEnvironment> v, UITraitCollection *before) { told++; }];
  p.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
  CHECK(told == 1 && style_of(p) == UIUserInterfaceStyleLight, "back to the screen's", "%d %ld", told,
        (long)style_of(p));
  // One that is on the screen when a controller takes it.
  UIView *shown = [UIView new];
  [p.view addSubview:shown];
  Page *q = [Page named:@"Q"];
  q.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
  told = 0;
  [shown registerForTraitChanges:@[ UITraitUserInterfaceStyle.class ]
                     withHandler:^(id<UITraitEnvironment> v, UITraitCollection *before) { told++; }];
  q.view = shown;
  CHECK(told == 1 && style_of(q) == UIUserInterfaceStyleDark, "a view on the screen that gets a controller", "%d",
        told);
  take();
}

// A child under a parent that is there already: it has appeared once the turn's layout is done.
static void children(UIWindow *w) {
  Page *r = root(w, @"R"), *k = [Page named:@"K"];
  (void)k.view;
  take();
  void (^add)(void) = ^{
    [r addChildViewController:k];
    [r.view addSubview:k.view];
    [k say:@"added"];
    k.view.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
      [k.view.topAnchor constraintEqualToAnchor:r.view.topAnchor constant:100],
      [k.view.leadingAnchor constraintEqualToAnchor:r.view.leadingAnchor constant:40],
      [k.view.widthAnchor constraintEqualToConstant:200],
      [k.view.heightAnchor constraintEqualToConstant:80],
    ]];
    [k didMoveToParentViewController:r];
  };
  void (^take_out)(void) = ^{
    [k willMoveToParentViewController:nil];
    [k.view removeFromSuperview];
    [k removeFromParentViewController];
  };
  add();
  until(^{ return [heard containsObject:@"K.+did"]; });
  SAME(take(), @"K.willMove K.+will K.added K.didMove K.+did", "a child has appeared after the turn it is added in");
  CHECK(CGRectEqualToRect(k.seen, CGRectMake(40, 100, 200, 80)), "in the place its constraints give it", "%g %g %g %g",
        k.seen.origin.x, k.seen.origin.y, k.seen.size.width, k.seen.size.height);
  take_out();
  SAME(take(), @"K.willLeave K.-will K.-did K.didLeave", "it leaves at once");
  add();
  take_out();
  spin(0.1);
  SAME(take(), @"K.willMove K.+will K.added K.didMove K.willLeave K.-will K.-did K.didLeave",
       "one that leaves in the same turn has not appeared");
  add();
  take_out();
  add();
  spin(0.1);
  CHECK([take() hasSuffix:@"K.didLeave K.willMove K.+will K.added K.didMove K.+did"], "and is back in that turn", "no");

  // Taken out of a parent that is itself on its way out.
  Page *full = [Page named:@"F"];
  full.modalPresentationStyle = UIModalPresentationFullScreen;
  [r presentViewController:full animated:YES completion:nil];
  [heard removeAllObjects];
  take_out();
  SAME(take(), @"K.willLeave K.-did K.didLeave", "a child leaves a parent that disappears");
  until(^{ return [heard containsObject:@"R.-did"]; });
  dismiss(r, NO);
  take();
}

// Hiding a window is leaving the screen for all that it shows.
static void hidden(UIWindow *w) {
  UIWindow *second = [[UIWindow alloc] initWithFrame:w.bounds];
  second.windowLevel = 10;
  Page *r = [Page named:@"R"], *k = [Page named:@"K"];
  [r addChildViewController:k];
  [r.view addSubview:k.view];
  [k didMoveToParentViewController:r];
  take();
  second.rootViewController = r;
  void (^show)(BOOL) = ^(BOOL shown) {
    second.hidden = !shown;
    spin(0.1);
  };
  show(YES);
  SAME(take(), @"R.+will K.+will K.+did R.+did", "a window that is shown");
  second.hidden = NO;
  second.hidden = YES;
  SAME(take(), @"R.-will K.-will K.-did R.-did", "a window that is hidden");
  spin(0.1);
  second.hidden = YES;
  SAME(take(), @"", "hidden again: nothing");
  // What is done to it meanwhile is heard when it is shown.
  Page *more = [Page named:@"M"];
  [r addChildViewController:more];
  [r.view addSubview:more.view];
  [more didMoveToParentViewController:r];
  spin(0.1);
  SAME(take(), @"M.willMove M.load M.didMove", "a child in a hidden window waits");
  second.hidden = NO;
  SAME(take(), @"R.+will K.+will M.+will", "shown again");
  until(^{ return [heard containsObject:@"R.+did"]; });
  SAME(take(), @"K.+did M.+did R.+did", "and there");
  second.hidden = YES;
  second.hidden = NO;
  second.hidden = YES;
  spin(0.1);
  SAME(take(), @"R.-will K.-will M.-will K.-did M.-did R.-did R.+will K.+will M.+will R.-will K.-will M.-will "
               @"K.-did M.-did R.-did", "on and off in one turn");
  show(YES);
  take();

  // A sheet is seen together with what is below it; a full screen alone.
  Page *s = [Page named:@"S"], *full = [Page named:@"F"];
  present(r, s, UIModalPresentationPageSheet, NO);
  take();
  show(NO);
  SAME(take(), @"R.-will K.-will M.-will S.-will K.-did M.-did R.-did S.-did", "with a sheet");
  show(YES);
  SAME(take(), @"R.+will K.+will M.+will S.+will K.+did M.+did R.+did S.+did", "and back with it");
  dismiss(r, NO);
  present(r, full, UIModalPresentationFullScreen, NO);
  take();
  show(NO);
  SAME(take(), @"F.-will F.-did", "with a full screen");
  show(YES);
  SAME(take(), @"F.+will F.+did", "and back with it");
  CHECK(!r.view.window, "what it covers stays away", "it is back");
  dismiss(r, NO);
  SAME(take(), @"F.-will R.+will K.+will M.+will K.+did M.+did R.+did F.-did", "until the dismissal");
  // In the context of a child.
  k.definesPresentationContext = YES;
  present(k, full, UIModalPresentationCurrentContext, NO);
  take();
  show(NO);
  SAME(take(), @"R.-will M.-will F.-will M.-did R.-did F.-did", "with one in a child's place");
  show(YES);
  SAME(take(), @"R.+will M.+will F.+will M.+did R.+did F.+did", "and back with it");
  dismiss(k, NO);
  show(NO);
  second.rootViewController = nil;
  [w makeKeyAndVisible];
  take();
}

// A child of the app's own in one of UIKit's containers, a player above the pages, is seen when the container is. The
// container has a page A in it.
static void beside(UIWindow *w, UIViewController *container, NSString *kind) {
  UIWindow *second = [[UIWindow alloc] initWithFrame:w.bounds];
  second.windowLevel = 10;
  void (^show)(BOOL) = ^(BOOL shown) {
    second.hidden = !shown;
    spin(0.1);
  };
  void (^hear)(NSString *, NSString *) = ^(NSString *want, NSString *what) {
    NSString *got = take();
    CHECK([got isEqual:want], "a child beside a container's own", "%s, %s: got %s, expected %s", kind.UTF8String,
          what.UTF8String, got.UTF8String, want.UTF8String);
  };
  Page *x = [Page named:@"X"], *full = [Page named:@"F"];
  x.view.frame = CGRectMake(0, 400, 320, 60);
  (void)full.view;
  second.rootViewController = container;
  show(YES);
  show(NO);
  take();
  [container addChildViewController:x];
  [container.view addSubview:x.view];
  [x didMoveToParentViewController:container];
  spin(0.1);
  hear(@"X.willMove X.didMove", @"added while the window is hidden");
  show(YES);
  hear(@"A.+will X.+will A.+did X.+did", @"the window is shown");
  show(NO);
  hear(@"A.-will X.-will A.-did X.-did", @"and hidden");
  show(YES);
  take();
  present(container, full, UIModalPresentationFullScreen, NO);
  hear(@"A.-will X.-will F.+will F.+did A.-did X.-did", @"a full screen covers it");
  dismiss(container, NO);
  hear(@"F.-will A.+will X.+will A.+did X.+did F.-did", @"and goes");
  [x willMoveToParentViewController:nil];
  [x.view removeFromSuperview];
  [x removeFromParentViewController];
  hear(@"X.willLeave X.-will X.-did X.didLeave", @"it is taken out");
  show(NO);
  second.rootViewController = nil;
  [w makeKeyAndVisible];
  take();
}
static void besides(UIWindow *w) {
  UIPageViewController *p =
      [[UIPageViewController alloc] initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll
                                      navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                                                    options:nil];
  [p setViewControllers:@[ [Page named:@"A"] ] direction:UIPageViewControllerNavigationDirectionForward animated:NO
             completion:nil];
  beside(w, p, @"pages");
}

// Many apps make their tabs, or the first controller of a stack, with addChildViewController:.
@interface Tabs : UITabBarController
@end
@implementation Tabs
- (void)viewDidLoad {
  [super viewDidLoad];
  for (NSString *name in @[ @"A", @"B", @"C" ]) {
    UINavigationController *nav = [[UINavigationController alloc] init];
    [nav addChildViewController:[Page named:name]];
    nav.tabBarItem.title = name;
    [self addChildViewController:nav];
  }
}
@end
static void byChildren(UIWindow *w) {
  Tabs *tabs = [Tabs new];
  w.rootViewController = nil;
  take();
  w.rootViewController = tabs;
  spin(0.2);
  CHECK([[tabs.tabBar.items valueForKey:@"title"] isEqual:(@[ @"A", @"B", @"C" ])], "children are tabs", "%s",
        [[tabs.tabBar.items valueForKey:@"title"] description].UTF8String);
  CHECK([tabs.childViewControllers isEqual:tabs.viewControllers] && tabs.selectedIndex == 0, "and the first is selected",
        "%lu", (unsigned long)tabs.selectedIndex);
  SAME(take(), @"A.willMove B.willMove C.willMove A.load A.didMove A.+will A.+did", "of three stacks one is shown");
  UINavigationController *nav = tabs.viewControllers[0], *second = tabs.viewControllers[1];
  Page *a = (Page *)nav.topViewController, *d = [Page named:@"D"], *e = [Page named:@"E"];
  CHECK(nav.viewControllers.count == 1 && a.view.window == w, "its view is on the screen", "it is not");
  [nav pushViewController:d animated:NO];
  spin(0.1);
  [nav addChildViewController:e];
  spin(0.1);
  CHECK(nav.topViewController == e && e.view.window == w && !a.view.window, "another child is pushed", "it is not");
  take();
  // One that leaves its parent is off the stack, wherever it was; the usual way to skip a step on the way back.
  [d removeFromParentViewController];
  CHECK([nav.viewControllers isEqual:(@[ a, e ])] && !d.parentViewController, "a child is off the stack at once", "%s",
        nav.viewControllers.description.UTF8String);
  spin(0.1);
  SAME(take(), @"D.willLeave D.didLeave", "and what is shown stays");
  [e removeFromParentViewController];
  CHECK(nav.topViewController == a && a.view.window == w && !e.parentViewController, "nor is the top one", "%s",
        nav.viewControllers.description.UTF8String);
  SAME(take(), @"E.willLeave E.-will A.+will E.-did A.+did E.didLeave", "which disappears");
  [nav presentViewController:e animated:NO completion:nil];  // raises for one that has a parent
  spin(0.1);
  CHECK(nav.presentedViewController == e, "it can be presented then", "it is not");
  [e dismissViewControllerAnimated:NO completion:nil];
  spin(0.1);
  // The others go while one is on its way, which it stays.
  [nav pushViewController:d animated:NO];
  [nav pushViewController:e animated:NO];
  spin(0.1);
  Page *f = [Page named:@"F"];
  [nav pushViewController:f animated:YES];
  spin(0.05);
  [d removeFromParentViewController];
  [e removeFromParentViewController];
  [nav.view layoutIfNeeded];
  CHECK(!d.parentViewController && nav.transitionCoordinator.animated && e.view.window, "the push goes on", "it does not");
  spin(0.6);
  CHECK([nav.viewControllers isEqual:(@[ a, f ])] && !e.parentViewController && !e.view.window && f.view.window == w,
        "and arrives", "%s", nav.viewControllers.description.UTF8String);
  [f removeFromParentViewController];
  take();
  tabs.selectedIndex = 1;
  spin(0.1);
  [nav removeFromParentViewController];
  spin(0.1);
  CHECK(tabs.viewControllers.count == 2 && tabs.tabBar.items.count == 2 && !nav.parentViewController, "a tab goes",
        "%s", tabs.viewControllers.description.UTF8String);
  CHECK(tabs.selectedViewController == second && tabs.selectedIndex == 0, "the selected one stays", "%lu",
        (unsigned long)tabs.selectedIndex);
  root(w, @"R");
  take();
}

// A page that does something, once, when it hears what `at` names.
@interface Eager : Page
@property(nonatomic, strong) NSMutableDictionary<NSString *, void (^)(void)> *at;
@end
@implementation Eager
- (void)say:(NSString *)what {
  [super say:what];
  void (^block)(void) = _at[what];
  _at[what] = nil;
  if (block) block();
}
@end
static Eager *eager(NSString *name) {
  Eager *p = [Eager named:name];
  p.at = [NSMutableDictionary dictionary];
  return p;
}
// Whether each page has heard of coming and going in turn, and the last of it is right for where its view is.
static NSString *wrong(NSArray<Page *> *pages, Page *shown) {
  for (Page *p in pages) {
    NSString *last = @"-did", *head = [p.name stringByAppendingString:@"."];
    for (NSString *entry in heard) {
      NSString *what = [entry substringFromIndex:head.length];
      if (![entry hasPrefix:head] || !([what hasPrefix:@"+"] || [what hasPrefix:@"-"])) continue;
      BOOL ok = [what isEqual:@"+will"]   ? [last hasPrefix:@"-"]
                : [what isEqual:@"-will"] ? [last hasPrefix:@"+"]
                                          : [last isEqual:[[what substringToIndex:1] stringByAppendingString:@"will"]];
      if (!ok) return [NSString stringWithFormat:@"%@ after %@%@", entry, head, last];
      last = what;
    }
    UIView *v = p.viewIfLoaded;
    BOOL there = v.window != nil;
    if (there != (p == shown)) return [NSString stringWithFormat:@"%@ in the window: %d", p.name, there];
    if (![last isEqual:there ? @"+did" : @"-did"]) return [NSString stringWithFormat:@"%@%@ was the last", head, last];
    if (there && fabs([v convertPoint:v.bounds.origin toView:nil].x) > 1)
      return [NSString stringWithFormat:@"%@ is beside the screen", p.name];
  }
  return nil;
}
#define SHOWS(vc, pages, name, ...) \
  do { \
    NSString *bad = wrong(pages, vc); \
    CHECK(!bad, name, "%s: %s", [NSString stringWithFormat:__VA_ARGS__].UTF8String, \
          [NSString stringWithFormat:@"%@ (%@)", bad, [heard componentsJoinedByString:@" "]].UTF8String); \
  } while (0)

// What many apps have to go on after a move: with its coordinator, or at once when there is none.
static void afterMove(UIViewController *container, void (^then)(void)) {
  id<UIViewControllerTransitionCoordinator> c = container.transitionCoordinator;
  if (c) [c animateAlongsideTransition:nil completion:^(id context) { then(); }];
  else then();
}

// Selects another tab, or changes the list, while a switch is on.
@interface TabMover : Mover <UITabBarControllerDelegate>
@property(nonatomic, copy) void (^asked)(void);
@end
@implementation TabMover
- (BOOL)tabBarController:(UITabBarController *)t shouldSelectViewController:(UIViewController *)vc {
  if (_asked) _asked();
  return YES;
}
- (id<UIViewControllerAnimatedTransitioning>)tabBarController:(UITabBarController *)t
           animationControllerForTransitionFromViewController:(UIViewController *)from
                                             toViewController:(UIViewController *)to {
  return self;
}
@end
static void tabsMeanwhile(UIWindow *w) {
  // The page that comes, and the one that goes, at each of their callbacks; with an animator, too.
  for (NSString *when in @[ @"C.load", @"C.+will", @"A.-will", @"A.-did", @"C.+did" ])
    for (int how = 0; how < 4; how++) {
      BOOL animated = how & 1, leaves = how & 2;
      Eager *a = eager(@"A"), *b = eager(@"B"), *c = eager(@"C");
      NSArray *all = @[ a, b, c ];
      UITabBarController *t = [UITabBarController new];
      TabMover *mover = [TabMover new];
      t.delegate = mover;
      t.viewControllers = all;
      w.rootViewController = t;
      until(^{ return [heard containsObject:@"A.+did"]; });
      take();
      [heard addObjectsFromArray:@[ @"A.+will", @"A.+did" ]];
      ([when hasPrefix:@"A"] ? a : c).at[[when substringFromIndex:2]] = ^{
        if (leaves) t.viewControllers = @[ b, a ];
        t.selectedIndex = 0;
      };
      if (animated) [t tabBar:t.tabBar didSelectItem:c.tabBarItem];
      else t.selectedIndex = 2;
      Page *want = leaves ? b : a;
      until(^{ return (BOOL)(want.viewIfLoaded.window && !c.viewIfLoaded.window && !t.transitionCoordinator); });
      spin(0.05);
      SHOWS(want, all, "another tab is selected in a callback", @"at %@, %d %d", when, animated, leaves);
      CHECK(t.selectedIndex == 0 && t.tabBar.selectedItem == want.tabBarItem, "which the bar marks", "%lu %s",
            (unsigned long)t.selectedIndex, t.tabBar.selectedItem.title.UTF8String);
      CHECK((c.parentViewController == nil) == leaves && a.parentViewController == t, "and the list has its children",
            "at %s, %d %d", when.UTF8String, animated, leaves);
      take();
    }
  // The list has another order, or is shorter, when the delegate has answered.
  Page *a = [Page named:@"A"], *b = [Page named:@"B"], *c = [Page named:@"C"];
  UITabBarController *t = [UITabBarController new];
  TabMover *mover = [TabMover new];
  t.viewControllers = @[ a, b, c ];
  t.delegate = mover;
  w.rootViewController = t;
  until(^{ return [heard containsObject:@"A.+did"]; });
  mover.asked = ^{ t.viewControllers = @[ a, c ]; };
  [t tabBar:t.tabBar didSelectItem:c.tabBarItem];
  spin(0.3);
  CHECK(t.selectedViewController == c && t.selectedIndex == 1, "the tab that was tapped", "%lu",
        (unsigned long)t.selectedIndex);
  SHOWS(c, (@[ a, c ]), "is shown", @"");
  take();

  // One that is taken off the list and put back in the same callback stays.
  mover.asked = nil;
  Eager *d = eager(@"D");
  NSArray *three = @[ a, c, d ];
  t.viewControllers = three;
  __block int went = 0;
  d.at[@"+will"] = ^{
    t.viewControllers = @[ a, c ];
    t.viewControllers = three;
    t.selectedIndex = 2;
  };
  // Its coordinator is of no use to those who ask when the switch is over.
  d.at[@"+did"] = ^{ afterMove(t, ^{ went++; }); };
  [t tabBar:t.tabBar didSelectItem:d.tabBarItem];
  spin(0.4);
  CHECK(d.parentViewController == t && d.view.window && t.selectedIndex == 2, "a tab that is put back", "%lu",
        (unsigned long)t.selectedIndex);
  CHECK(went == 1, "what waits for a switch that is over", "ran %d times", went);

  // The results of a search are a child of the controller they cover, and no tab.
  Page *results = [Page named:@"S"];
  UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:results];
  t.delegate = nil;
  t.navigationItem.searchController = search;
  w.rootViewController = [[UINavigationController alloc] initWithRootViewController:t];
  spin(0.1);
  search.active = YES;
  search.showsSearchResultsController = YES;
  spin(0.1);
  CHECK(results.parentViewController == t && results.view.window, "a search over tabs has its results there", "no");
  t.selectedIndex = 0;
  t.viewControllers = @[ a, c ];
  spin(0.1);
  CHECK(results.parentViewController == t && !d.parentViewController, "which stay when the tabs change", "%s",
        t.childViewControllers.description.UTF8String);
  search.active = NO;
  spin(0.1);
  CHECK(!results.parentViewController && !results.view.window, "and go with the search", "they do not");
  take();
}

// The stack changes at a callback, and the move is asked for at once: helpers with a completion read the coordinator.
static void stackMeanwhile(UIWindow *w) {
  for (NSString *when in @[ @"B.load", @"A.-will", @"B.+will", @"A.-did", @"B.+did" ])
    for (int how = 0; how < 4; how++) {
      BOOL animated = how & 1, replaces = how & 2;
      Eager *a = eager(@"A"), *b = eager(@"B");
      Page *x = [Page named:@"X"];
      UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:a];
      w.rootViewController = n;
      until(^{ return [heard containsObject:@"A.+did"]; });
      take();
      [heard addObjectsFromArray:@[ @"A.+will", @"A.+did" ]];
      ([when hasPrefix:@"A"] ? a : b).at[[when substringFromIndex:2]] = ^{
        if (replaces) [n setViewControllers:@[ a, x ] animated:animated];
        else [n popViewControllerAnimated:animated];
        (void)n.transitionCoordinator;
        [n.view layoutIfNeeded];
      };
      [n pushViewController:b animated:animated];
      Page *want = replaces ? x : a;
      until(^{ return (BOOL)(want.viewIfLoaded.window && !b.parentViewController && !n.transitionCoordinator); });
      spin(0.05);
      SHOWS(want, (@[ a, b, x ]), "the stack changes in a callback", @"at %@, %d %d", when, animated, replaces);
      CHECK(n.topViewController == want && !b.parentViewController && !n.transitionCoordinator, "and nothing is left",
            "at %s, %d %d: %s", when.UTF8String, animated, replaces, n.viewControllers.description.UTF8String);
      CHECK(![when isEqual:@"B.load"] || ![heard containsObject:@"B.+will"],
            "one that takes itself off the stack in its viewDidLoad does not appear", "it does");
      take();
    }

  // One that has been pushed while another was on its way leaves the stack before its turn comes.
  Mover *mover = [Mover new];
  Eager *a = eager(@"A"), *b = eager(@"B");
  Page *c = [Page named:@"C"];
  UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:a];
  void (^start)(NSArray *) = ^(NSArray *stack) {
    n.viewControllers = stack;
    spin(0.15);
    take();
    for (Page *p in stack) [heard addObjectsFromArray:@[ [p.name stringByAppendingString:@".+will"],
                                                         [p.name stringByAppendingString:@".+did"] ]];
  };
  w.rootViewController = n;
  start(@[ a ]);
  __weak Eager *weak = b;
  b.at[@"+did"] = ^{ n.viewControllers = @[ a, weak ]; };
  [n pushViewController:b animated:YES];
  [w layoutIfNeeded];
  [n pushViewController:c animated:YES];
  spin(0.6);
  CHECK(!c.viewLoaded && !c.parentViewController, "one that is off the stack again is not shown", "%s",
        [heard componentsJoinedByString:@" "].UTF8String);
  SHOWS(b, (@[ a, b, c ]), "the one below it is", @"");

  // What is pushed from a viewDidAppear: is still to come: it is pushed, not popped to, and arrives when it is there.
  n.delegate = mover;
  start(@[ a ]);
  __block BOOL coming = NO;
  Eager *d = eager(@"D");
  d.at[@"+will"] = ^{ coming = d.isMovingToParentViewController; };
  b.at[@"+did"] = ^{ [n pushViewController:d animated:YES]; };
  [n pushViewController:b animated:YES];
  until(^{ return [heard containsObject:@"D.didMove"]; });
  CHECK(mover.operation == UINavigationControllerOperationPush && coming, "a push from viewDidAppear:", "%ld %d",
        (long)mover.operation, coming);
  SAME([[heard subarrayWithRange:NSMakeRange(heard.count - 2, 2)] componentsJoinedByString:@" "], @"D.+did D.didMove",
       "which arrives when it is there");

  // A pop that is called off has put the stack back when its controllers hear of it.
  start(@[ a, b ]);
  mover.callsOff = YES;
  b.at[@"+did"] = ^{
    mover.callsOff = NO;
    [n pushViewController:c animated:NO];
  };
  [n popViewControllerAnimated:YES];
  until(^{ return [heard containsObject:@"C.+did"]; });
  CHECK([n.viewControllers isEqual:(@[ a, b, c ])] && c.view.window, "a push after a pop that was called off", "%s",
        n.viewControllers.description.UTF8String);

  // Those who ask for the coordinator when a move is over do not get that of this move, which takes nothing any more.
  start(@[ a, b ]);
  __block int went = 0;
  mover.callsOff = YES;
  b.at[@"+will"] = ^{ afterMove(n, ^{ went++; }); };
  [n popViewControllerAnimated:YES];
  until(^{ return [heard containsObject:@"A.-did"]; });
  spin(0.05);
  CHECK(went == 1, "what goes with a page that comes back", "ran %d times", went);
  mover.callsOff = NO;
  n.delegate = nil;
  start(@[ a, b ]);
  went = 0;
  b.at[@"-did"] = ^{
    [n pushViewController:c animated:YES];
    afterMove(n, ^{ went++; });
  };
  [n popViewControllerAnimated:YES];
  until(^{ return [heard containsObject:@"C.+did"]; });
  spin(0.05);
  CHECK(went == 1 && n.topViewController == c && c.view.window, "a push from viewDidDisappear: with a completion",
        "ran %d times", went);

  // One that is popped while the stack is covered is let go of, though no move takes it away.
  __weak Page *gone;
  start(@[ a ]);
  @autoreleasepool {
    Page *e = gone = [Page named:@"E"];
    [n pushViewController:e animated:YES];
    until(^{ return [heard containsObject:@"E.didMove"]; });
    spin(0.05);
  }
  @autoreleasepool {
    present(n, [Page named:@"M"], UIModalPresentationFullScreen, NO);
    [n popViewControllerAnimated:NO];
    dismiss(n, NO);
    spin(0.1);
  }
  CHECK(!gone && a.view.window, "a page that is popped out of sight is freed", "it is not");
  take();
}

// Pages, with a finger on them: the scroll view says so, and is moved by hand.
@interface Held : UIScrollView
@end
static BOOL holding;
@implementation Held
- (BOOL)isDragging { return holding; }
@end
@interface Book : Album <UIPageViewControllerDelegate>
@property(nonatomic, copy) void (^will)(void);
@property(nonatomic) int turns, done, undone;
@end
@implementation Book
- (NSInteger)presentationCountForPageViewController:(UIPageViewController *)p { return 0; }
- (void)pageViewController:(UIPageViewController *)p willTransitionToViewControllers:(NSArray *)to {
  _turns++;
  if (_will) _will();
}
- (void)pageViewController:(UIPageViewController *)p didFinishAnimating:(BOOL)finished
    previousViewControllers:(NSArray *)before transitionCompleted:(BOOL)completed {
  if (completed) _done++;
  else _undone++;
}
@end
static void pagesMeanwhile(UIWindow *w) {
  for (NSString *when in @[ @"will", @"A.-will", @"B.load", @"B.+will", @"A.-did", @"B.+did" ])
    for (int how = 0; how < 4; how++) {
      BOOL animated = how & 1, finger = how & 2;
      if (!finger && [when isEqual:@"will"]) continue;  // the delegate hears only of what the user does
      Eager *a = eager(@"A"), *b = eager(@"B"), *c = eager(@"C");
      Book *book = [Book new];
      book.pages = @[ a, b, c ];
      UIPageViewController *p =
          [[UIPageViewController alloc] initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll
                                          navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                                                        options:nil];
      p.dataSource = book;
      p.delegate = book;
      void (^set)(Page *, BOOL) = ^(Page *page, BOOL moves) {
        [p setViewControllers:@[ page ] direction:UIPageViewControllerNavigationDirectionForward animated:moves
                   completion:nil];
      };
      set(a, NO);
      w.rootViewController = p;
      until(^{ return [heard containsObject:@"A.+did"]; });
      spin(0.05);
      take();
      [heard addObjectsFromArray:@[ @"A.+will", @"A.+did" ]];
      __block BOOL says = NO;
      void (^back)(void) = ^{
        set(a, animated);
        says = p.viewControllers[0] == a;
      };
      if (![when isEqual:@"will"]) ([when hasPrefix:@"A"] ? a : b).at[[when substringFromIndex:2]] = back;
      else book.will = back;
      if (finger) {
        UIScrollView *s = (UIScrollView *)a.view.superview;
        object_setClass(s, [Held class]);
        double wide = s.bounds.size.width;
        holding = YES;
        for (int i = 1; i <= 8; i++) [s setContentOffset:CGPointMake(s.contentOffset.x + wide / 10, 0)];
        holding = NO;
        [s.delegate scrollViewDidEndDragging:s willDecelerate:NO];
      } else {
        set(b, YES);
      }
      until(^{ return (BOOL)(a.view.window && !b.parentViewController); });
      spin(0.05);
      SHOWS(a, (@[ a, b, c ]), "another page is set in a callback", @"at %@, %d %d", when, animated, finger);
      CHECK(says && p.viewControllers[0] == a && p.childViewControllers.count == 1 && !b.parentViewController,
            "and is the one there", "at %s, %d %d: %s", when.UTF8String, animated, finger,
            p.childViewControllers.description.UTF8String);
      if ([when isEqual:@"will"])
        CHECK(book.turns == 1 && book.done == 0 && book.undone == 1 && !b.viewLoaded,
              "a move that is forbidden does not begin", "%d %d %d", book.turns, book.done, book.undone);
      take();
    }

  // Another one is set before a page has arrived.
  Page *a = [Page named:@"A"], *b = [Page named:@"B"];
  UIPageViewController *p =
      [[UIPageViewController alloc] initWithTransitionStyle:UIPageViewControllerTransitionStyleScroll
                                      navigationOrientation:UIPageViewControllerNavigationOrientationHorizontal
                                                    options:nil];
  void (^set)(Page *) = ^(Page *page) {
    [p setViewControllers:@[ page ] direction:UIPageViewControllerNavigationDirectionForward animated:YES
               completion:^(BOOL finished) { [page say:@"set"]; }];
  };
  set(a);
  w.rootViewController = p;
  until(^{ return [heard containsObject:@"A.+did"]; });
  take();
  set(b);
  spin(0.1);
  set(a);
  CHECK(a.view.window && a.parentViewController == p, "the way back begins at once", "no");
  until(^{ return [heard containsObject:@"A.set"]; });
  SAME(take(), @"B.willMove B.load A.-will B.+will A.-did B.+did B.didMove A.willLeave A.didLeave B.set "
               @"A.willMove B.-will A.+will B.-did A.+did A.didMove B.willLeave B.didLeave A.set",
       "a page that is on its way gets there first");
}

void lifecycle(UIWindow *w) {
  byChildren(w);
  returning(w);
  calledOff(w);
  pages(w);
  styles(w);
  children(w);
  hidden(w);
  besides(w);
  tabsMeanwhile(w);
  stackMeanwhile(w);
  pagesMeanwhile(w);
}
