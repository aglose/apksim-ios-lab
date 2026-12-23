#import "../controls/Bars_Private.h"
#import "VC_Private.h"

@implementation UITabBarController {
  UITabBar *_bar;
  UIView *_content;
  NSArray<UIViewController *> *_tabs;
  NSUInteger _index;  // NSNotFound without tabs
  UIViewController *_shown;
  ApxTransition *_move;
  UINavigationController *_more;
}

- (instancetype)initWithNibName:(NSString *)nib bundle:(NSBundle *)bundle {
  if ((self = [super initWithNibName:nib bundle:bundle])) {
    _index = NSNotFound;
    _bar = [[UITabBar alloc] initWithFrame:CGRectMake(0, 0, UIScreen.mainScreen.bounds.size.width, 49)];
    _bar.delegate = self;
  }
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    _index = NSNotFound;
    _bar = [c decodeObjectForKey:@"UITabBar"] ?: [[UITabBar alloc] initWithFrame:CGRectMake(0, 0, 375, 49)];
    _bar.delegate = self;
    NSArray *children = [c decodeObjectForKey:@"UIViewControllers"] ?: [c decodeObjectForKey:@"UIChildViewControllers"];
    if (children.count) self.viewControllers = children;
  }
  return self;
}
- (void)loadView {
  ApxContainerView *v = [[ApxContainerView alloc] initWithFrame:UIScreen.mainScreen.bounds];
  v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  _content = [[UIView alloc] initWithFrame:v.bounds];
  _content.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [v addSubview:_content];
  [v addSubview:_bar];
  self.view = v;
}

// ---- Tabs ----

- (UITabBar *)tabBar { return _bar; }
- (NSArray<UIViewController *> *)viewControllers { return _tabs; }
- (void)setViewControllers:(NSArray<UIViewController *> *)controllers {
  [self setViewControllers:controllers animated:NO];
}
- (void)setViewControllers:(NSArray<UIViewController *> *)controllers animated:(BOOL)animated {
  UIViewController *selected = self.selectedViewController;
  for (UIViewController *vc in _tabs)
    if (![controllers containsObject:vc]) {
      [vc willMoveToParentViewController:nil];
      if (vc == _shown) {
        [vc->_view removeFromSuperview];
        _shown = nil;
      }
      [vc removeFromParentViewController];
    }
  NSArray *old = _tabs;
  _tabs = [controllers copy];
  for (UIViewController *vc in _tabs) {
    BOOL added = ![old containsObject:vc];
    [self addChildViewController:vc];
    if (added) [vc didMoveToParentViewController:self];
  }
  if (_tabs.count > 5) apx_gap("UITabBarController: more than five tabs are all shown, there is no More tab");
  [self _apxSyncItems];
  NSUInteger at = selected ? [_tabs indexOfObjectIdenticalTo:selected] : NSNotFound;
  if (at == NSNotFound) at = _tabs.count ? MIN(_index == NSNotFound ? 0 : _index, _tabs.count - 1) : NSNotFound;
  [self _apxSelect:at animator:nil];
}
- (void)_apxSyncItems {
  NSMutableArray *items = [NSMutableArray array];
  for (UIViewController *vc in _tabs) [items addObject:vc.tabBarItem];
  if (![_bar.items isEqualToArray:items]) _bar.items = items;
  _bar.selectedItem = _index < _tabs.count ? _tabs[_index].tabBarItem : nil;
}
- (NSUInteger)selectedIndex { return _index; }
- (void)setSelectedIndex:(NSUInteger)index {
  if (index != NSNotFound && index >= _tabs.count && _tabs.count) return;
  if (!_tabs.count) {
    _index = index;
    return;
  }
  [self _apxSelect:index animator:nil];
}
- (UIViewController *)selectedViewController { return _index < _tabs.count ? _tabs[_index] : nil; }
- (void)setSelectedViewController:(UIViewController *)vc {
  NSUInteger at = vc ? [_tabs indexOfObjectIdenticalTo:vc] : NSNotFound;
  if (vc && at == NSNotFound)
    [NSException
         raise:NSInvalidArgumentException
        format:
            @"-[UITabBarController setSelectedViewController:] only a view controller in the tab bar controller's list "
            @"of view controllers can be selected."];
  [self _apxSelect:at animator:nil];
}
- (void)_apxSelect:(NSUInteger)index animator:(id<UIViewControllerAnimatedTransitioning>)animator {
  _index = index;
  [self _apxSyncItems];
  if (_view) [self _apxShowSelected:animator];
  apx_vc_status_bar_changed();
}
- (void)_apxShowSelected:(id<UIViewControllerAnimatedTransitioning>)animator {
  UIViewController *to = self.selectedViewController, *from = _shown;
  if (to == from) {
    [_view setNeedsLayout];
    return;
  }
  [_move finishNow];
  from = _shown;
  _shown = to;
  BOOL seen = _appearance == ApxAppeared && from && from->_appearance == ApxAppeared && to;
  if (!seen) {
    [from.viewIfLoaded removeFromSuperview];
    if (to) {
      [to loadViewIfNeeded];
      to->_view.frame = [self _apxFrameFor:to];
      [_content addSubview:to->_view];
    }
    [_view setNeedsLayout];
    return;
  }
  // The new tab's controller hears first, unlike with a navigation controller.
  from->_managed = to->_managed = YES;
  [to loadViewIfNeeded];
  apx_vc_begin(to, YES, animator != nil);
  apx_vc_begin(from, NO, animator != nil);
  to->_view.frame = [self _apxFrameFor:to];
  void (^done)(BOOL) = ^(BOOL completed) {
    if (to->_view.superview != self->_content) [self->_content addSubview:to->_view];
    [from->_view removeFromSuperview];
    apx_vc_end(from);
    apx_vc_end(to);
    from->_managed = to->_managed = NO;
    self->_move = nil;
    [self->_view setNeedsLayout];
  };
  if (!animator) {
    [_content addSubview:to->_view];
    [_view setNeedsLayout];
    [_view layoutIfNeeded];
    done(YES);
    return;
  }
  ApxTransition *t = _move = [[ApxTransition alloc] init];
  t.from = from, t.to = to, t.fromView = from->_view, t.toView = to->_view;
  t.container = _content;
  t.animates = YES;
  t.fromStart = t.fromEnd = t.toStart = t.toEnd = to->_view.frame;
  t.animator = animator;
  t.finished = done;
  [t run];
}
- (void)tabBar:(UITabBar *)bar didSelectItem:(UITabBarItem *)item {
  NSUInteger at = [bar.items indexOfObjectIdenticalTo:item];
  if (at >= _tabs.count) return;
  UIViewController *vc = _tabs[at], *before = self.selectedViewController;
  id<UITabBarControllerDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(tabBarController:shouldSelectViewController:)] &&
      ![d tabBarController:self shouldSelectViewController:vc])
    return;
  if (vc == before) {
    // Tapping the tab that is on goes back to its start.
    if ([vc isKindOfClass:[UINavigationController class]]) {
      UINavigationController *nav = (UINavigationController *)vc;
      if (nav.viewControllers.count > 1) {
        [nav popToRootViewControllerAnimated:YES];
      } else {
        UIScrollView *s = nav.topViewController.viewIfLoaded ? apx_vc_content_scroll(nav.topViewController) : nil;
        if (s.scrollsToTop)
          [s setContentOffset:CGPointMake(s.contentOffset.x, -s.adjustedContentInset.top) animated:YES];
      }
    }
  } else {
    id<UIViewControllerAnimatedTransitioning> animator = nil;
    if ([d respondsToSelector:@selector(tabBarController:
                                  animationControllerForTransitionFromViewController:toViewController:)])
      animator = [d tabBarController:self
          animationControllerForTransitionFromViewController:before
                                            toViewController:vc];
    [self _apxSelect:at animator:animator];
  }
  if ([d respondsToSelector:@selector(tabBarController:didSelectViewController:)])
    [d tabBarController:self didSelectViewController:vc];
}
- (UINavigationController *)moreNavigationController {
  if (!_more) _more = [[UINavigationController alloc] init];
  return _more;
}
- (void)setCustomizableViewControllers:(NSArray<UIViewController *> *)controllers {
  _customizableViewControllers = [controllers copy];
}

- (NSArray<UIViewController *> *)_apxVisibleChildren { return _shown ? @[ _shown ] : @[]; }
- (void)_apxPrepareToAppear {
  if (_shown != self.selectedViewController || !_shown) [self _apxShowSelected:nil];
}
- (UIViewController *)_apxTopChild { return self.selectedViewController; }
- (id<UIViewControllerTransitionCoordinator>)transitionCoordinator { return _move ?: [super transitionCoordinator]; }

// ---- Layout ----

- (BOOL)_apxBarGone { return _bar.hidden || [self.selectedViewController _apxHidesBottomBar]; }
- (double)_apxBarHeight { return 49 + _view.safeAreaInsets.bottom; }
- (CGRect)_apxFrameFor:(UIViewController *)vc {
  CGRect b = _content.bounds;
  if (![self _apxBarGone] && !_bar.translucent && !vc.extendedLayoutIncludesOpaqueBars)
    b.size.height -= [self _apxBarHeight];
  return b;
}
- (UIEdgeInsets)_apxInsetsForChild:(UIViewController *)child inherited:(UIEdgeInsets)i {
  if ([self _apxBarGone]) return i;
  CGRect f = [self _apxFrameFor:child];
  i.bottom = MAX(0, [self _apxBarHeight] - (_view.bounds.size.height - CGRectGetMaxY(f)));
  return i;
}
- (void)_apxLayoutContainer {
  if (_shown != self.selectedViewController) [self _apxShowSelected:nil];
  _content.frame = _view.bounds;
  if (_shown && !_move) {
    CGRect f = [self _apxFrameFor:_shown];
    if (!CGRectEqualToRect(_shown->_view.frame, f)) _shown->_view.frame = f;
  }
  [_shown.viewIfLoaded _apxInvalidateSafeArea];
  CGRect b = _view.bounds;
  double h = [self _apxBarHeight];
  // A pushed controller that hides the bar takes it along to the left.
  BOOL gone = [self.selectedViewController _apxHidesBottomBar];
  CGRect f = CGRectMake(gone ? (apx_right_to_left(_view) ? b.size.width : -b.size.width) : 0, b.size.height - h,
                        b.size.width, h);
  if (!CGRectEqualToRect(_bar.frame, f)) _bar.frame = f;
}
- (void)_apxItemChanged {
  if (_tabs) [self _apxSyncItems];
  [_view setNeedsLayout];
}

// ---- Status bar and orientation ----

- (UIViewController *)childViewControllerForStatusBarStyle { return self.selectedViewController; }
- (UIViewController *)childViewControllerForStatusBarHidden { return self.selectedViewController; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
  id<UITabBarControllerDelegate> d = _delegate;
  return [d respondsToSelector:@selector(tabBarControllerSupportedInterfaceOrientations:)]
             ? [d tabBarControllerSupportedInterfaceOrientations:self] : [super supportedInterfaceOrientations];
}
@end
