// Split view controllers as they are in a compact width: everything in one navigation controller.
#import "VC_Private.h"

@implementation UISplitViewController {
  NSMutableDictionary<NSNumber *, UIViewController *> *_columns;
  NSArray<UIViewController *> *_controllers;
  UIViewController *_main;  // what fills the view
  BOOL _collapsedOnce;
  UIBarButtonItem *_modeItem;
}
- (instancetype)initWithStyle:(UISplitViewControllerStyle)style {
  if ((self = [self initWithNibName:nil bundle:nil])) _style = style;
  return self;
}
- (instancetype)initWithNibName:(NSString *)nib bundle:(NSBundle *)bundle {
  if ((self = [super initWithNibName:nib bundle:bundle])) {
    _columns = [NSMutableDictionary dictionary];
    _presentsWithGesture = YES;
  }
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    _columns = [NSMutableDictionary dictionary];
    _presentsWithGesture = YES;
    NSArray *children = [c decodeObjectForKey:@"UIViewControllers"] ?: [c decodeObjectForKey:@"UIChildViewControllers"];
    if (children.count) self.viewControllers = children;
  }
  return self;
}
- (void)loadView {
  if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad)
    apx_gap("UISplitViewController: columns side by side; it is shown collapsed");
  ApxContainerView *v = [[ApxContainerView alloc] initWithFrame:UIScreen.mainScreen.bounds];
  v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  self.view = v;
}
- (BOOL)isCollapsed { return YES; }
- (UISplitViewControllerDisplayMode)displayMode { return UISplitViewControllerDisplayModeSecondaryOnly; }
- (UIBarButtonItem *)displayModeButtonItem {
  if (!_modeItem) {
    _modeItem = [[UIBarButtonItem alloc] initWithImage:nil style:UIBarButtonItemStylePlain target:nil action:NULL];
    _modeItem.hidden = YES;
  }
  return _modeItem;
}

static UINavigationController *wrapped(UIViewController *vc) {
  if (!vc || [vc isKindOfClass:[UINavigationController class]]) return (UINavigationController *)vc;
  return [[UINavigationController alloc] initWithRootViewController:vc];
}
- (void)setViewController:(UIViewController *)vc forColumn:(UISplitViewControllerColumn)column {
  _columns[@(column)] = vc;
  if (_main) [self _apxCollapse];
}
- (UIViewController *)viewControllerForColumn:(UISplitViewControllerColumn)column { return _columns[@(column)]; }
- (NSArray<UIViewController *> *)viewControllers {
  if (_style == UISplitViewControllerStyleUnspecified) return _main ? @[ _main ] : _controllers ?: @[];
  return _main ? @[ _main ] : _columns.allValues;
}
- (void)setViewControllers:(NSArray<UIViewController *> *)controllers {
  _controllers = [controllers copy];
  if (_main) [self _apxCollapse];
}

- (void)_apxPush:(UIViewController *)vc animated:(BOOL)animated {
  UINavigationController *nav =
      [_main isKindOfClass:[UINavigationController class]] ? (UINavigationController *)_main : nil;
  if (!vc || !nav) return;
  NSArray *more =
      [vc isKindOfClass:[UINavigationController class]] ? ((UINavigationController *)vc).viewControllers : @[ vc ];
  NSMutableArray *stack = [nav.viewControllers mutableCopy];
  // Controllers of the column that are there already are what the user goes back to.
  for (UIViewController *v in more)
    if ([stack containsObject:v])
      [stack removeObjectsInRange:NSMakeRange([stack indexOfObject:v], stack.count - [stack indexOfObject:v])];
  [stack addObjectsFromArray:more];
  [nav setViewControllers:stack animated:animated];
}
- (void)_apxCollapse {
  UIViewController *primary, *secondary, *middle = nil, *compact = nil;
  id<UISplitViewControllerDelegate> d = _delegate;
  if (_style == UISplitViewControllerStyleUnspecified) {
    primary = _controllers.firstObject, secondary = _controllers.count > 1 ? _controllers[1] : nil;
  } else {
    compact = _columns[@(UISplitViewControllerColumnCompact)];
    primary = _columns[@(UISplitViewControllerColumnPrimary)],
    secondary = _columns[@(UISplitViewControllerColumnSecondary)];
    middle = _columns[@(UISplitViewControllerColumnSupplementary)];
  }
  UIViewController *main = compact;
  if (!main && [(NSObject *)d respondsToSelector:@selector(primaryViewControllerForCollapsingSplitViewController:)])
    main = [d primaryViewControllerForCollapsingSplitViewController:self];
  if (!main) main = _style == UISplitViewControllerStyleUnspecified ? primary : wrapped(primary ?: middle ?: secondary);
  if (main != _main) {
    [_main willMoveToParentViewController:nil];
    [_main.viewIfLoaded removeFromSuperview];
    [_main removeFromParentViewController];
    _main = main;
    if (main) {
      [self addChildViewController:main];
      main.view.frame = _view.bounds;
      main.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
      [_view addSubview:main.view];
      [main didMoveToParentViewController:self];
    }
  }
  if (compact || !secondary || primary == secondary) return;
  if (_style == UISplitViewControllerStyleUnspecified) {
    if ([(NSObject *)d respondsToSelector:@selector(splitViewController:
                                              collapseSecondaryViewController:ontoPrimaryViewController:)] &&
        [d splitViewController:self collapseSecondaryViewController:secondary ontoPrimaryViewController:primary])
      return;
    [self _apxPush:secondary animated:NO];
    return;
  }
  UISplitViewControllerColumn top = UISplitViewControllerColumnSecondary;
  if ([(NSObject *)d respondsToSelector:@selector(splitViewController:topColumnForCollapsingToProposedTopColumn:)])
    top = [d splitViewController:self topColumnForCollapsingToProposedTopColumn:top];
  if (middle && top != UISplitViewControllerColumnPrimary) [self _apxPush:middle animated:NO];
  if (top == UISplitViewControllerColumnSecondary) [self _apxPush:secondary animated:NO];
}
- (void)_apxPrepareToAppear {
  if (!_main) [self _apxCollapse];
}
- (void)_apxLayoutContainer {
  if (!_main) [self _apxCollapse];
}
- (UIViewController *)_apxTopChild { return _main; }

- (void)showColumn:(UISplitViewControllerColumn)column {
  UIViewController *vc = _columns[@(column)];
  if (!_main) return;
  if (column == UISplitViewControllerColumnPrimary) {
    if ([_main isKindOfClass:[UINavigationController class]]) {
      UIViewController *root = [vc isKindOfClass:[UINavigationController class]]
                                   ? ((UINavigationController *)vc).viewControllers.firstObject
                                   : vc;
      UINavigationController *nav = (UINavigationController *)_main;
      if ([nav.viewControllers containsObject:root]) [nav popToViewController:root animated:YES];
    }
    return;
  }
  [self _apxPush:vc animated:YES];
}
- (void)hideColumn:(UISplitViewControllerColumn)column {
  UIViewController *vc = _columns[@(column)];
  UINavigationController *nav =
      [_main isKindOfClass:[UINavigationController class]] ? (UINavigationController *)_main : nil;
  UIViewController *root = [vc isKindOfClass:[UINavigationController class]]
                               ? ((UINavigationController *)vc).viewControllers.firstObject
                               : vc;
  NSUInteger at = root ? [nav.viewControllers indexOfObjectIdenticalTo:root] : NSNotFound;
  if (at != NSNotFound && at > 0) [nav popToViewController:nav.viewControllers[at - 1] animated:YES];
}
- (void)showViewController:(UIViewController *)vc sender:(id)sender {
  id<UISplitViewControllerDelegate> d = _delegate;
  if ([(NSObject *)d respondsToSelector:@selector(splitViewController:showViewController:sender:)] &&
      [d splitViewController:self showViewController:vc sender:sender])
    return;
  [self _apxPush:vc animated:YES];
}
- (void)showDetailViewController:(UIViewController *)vc sender:(id)sender {
  id<UISplitViewControllerDelegate> d = _delegate;
  if ([(NSObject *)d respondsToSelector:@selector(splitViewController:showDetailViewController:sender:)] &&
      [d splitViewController:self showDetailViewController:vc sender:sender])
    return;
  if (![_main isKindOfClass:[UINavigationController class]])
    [self presentViewController:vc animated:YES completion:nil];
  else [self _apxPush:vc animated:YES];
}
@end
