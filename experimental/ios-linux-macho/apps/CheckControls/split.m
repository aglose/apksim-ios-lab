// Split views: one navigation controller on a phone, columns on an iPad (check.py runs the app as both).
#import "check.h"

static void spin(double seconds) {
  [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static BOOL until(BOOL (^done)(void)) {
  for (int i = 0; i < 400 && !done(); i++) spin(0.025);
  return done();
}
static UIViewController *page(NSString *title) {
  UIViewController *vc = [[UIViewController alloc] init];
  vc.title = title;
  vc.view.backgroundColor = UIColor.systemBackgroundColor;
  return vc;
}
static NSString *titles(UINavigationController *n) {
  return [[n.viewControllers valueForKey:@"title"] componentsJoinedByString:@" "];
}

@interface SplitLog : NSObject <UISplitViewControllerDelegate>
@property(nonatomic) NSMutableArray<NSString *> *log;
@property(nonatomic) BOOL drops;
@end
@implementation SplitLog
- (void)splitViewController:(UISplitViewController *)svc willChangeToDisplayMode:(UISplitViewControllerDisplayMode)mode {
  [_log addObject:[NSString stringWithFormat:@"mode %ld", (long)mode]];
}
- (BOOL)splitViewController:(UISplitViewController *)s collapseSecondaryViewController:(UIViewController *)secondary
    ontoPrimaryViewController:(UIViewController *)primary {
  return _drops;
}
@end

static void phone(UIWindow *w) {
  UINavigationController *list = [[UINavigationController alloc] initWithRootViewController:page(@"List")],
                         *detail = [[UINavigationController alloc] initWithRootViewController:page(@"Detail")];
  SplitLog *d = [[SplitLog alloc] init];
  UISplitViewController *s = [[UISplitViewController alloc] init];
  s.delegate = d;
  s.viewControllers = @[ list, detail ];
  w.rootViewController = s;
  until(^{ return (BOOL)(list.topViewController.viewIfLoaded.window != nil); });
  CHECK(s.collapsed && s.viewControllers.count == 1 && s.viewControllers[0] == list, "collapsed on a phone", "no");
  SAME(titles(list), @"List Detail", "the second one is pushed onto the first");
  d.drops = YES;
  s = [[UISplitViewController alloc] init];
  s.delegate = d;
  list = [[UINavigationController alloc] initWithRootViewController:page(@"List")];
  s.viewControllers = @[ list, [[UINavigationController alloc] initWithRootViewController:page(@"Detail")] ];
  w.rootViewController = s;
  until(^{ return (BOOL)(list.topViewController.viewIfLoaded.window != nil); });
  SAME(titles(list), @"List", "unless the delegate deals with it");
  [s showDetailViewController:page(@"Other") sender:nil];
  until(^{ return (BOOL)(list.topViewController.viewIfLoaded.window != nil); });
  SAME(titles(list), @"List Other", "details are pushed");
}

static void tablet(UIWindow *w) {
  UINavigationController *list = [[UINavigationController alloc] initWithRootViewController:page(@"List")],
                         *detail = [[UINavigationController alloc] initWithRootViewController:page(@"Detail")];
  SplitLog *d = [[SplitLog alloc] init];
  d.log = [NSMutableArray array];
  UISplitViewController *s = [[UISplitViewController alloc] init];
  s.delegate = d;
  s.viewControllers = @[ list, detail ];
  s.preferredDisplayMode = UISplitViewControllerDisplayModeAllVisible;
  w.rootViewController = s;
  until(^{ return (BOOL)(list.viewIfLoaded.window && detail.viewIfLoaded.window); });
  [w layoutIfNeeded];
  CGSize all = w.bounds.size;
  CHECK(!s.collapsed && s.displayMode == UISplitViewControllerDisplayModeAllVisible, "side by side", "%ld",
        (long)s.displayMode);
  FRAME(list.view, 0, 0, 320, all.height, "the first column");
  FRAME(detail.view, 320.5, 0, all.width - 320.5, all.height, "the second has the rest");
  CHECK(list.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassCompact &&
            detail.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassRegular,
        "the narrow one is compact", "%ld and %ld", (long)list.traitCollection.horizontalSizeClass,
        (long)detail.traitCollection.horizontalSizeClass);
  s.preferredPrimaryColumnWidth = 250;
  [w setNeedsLayout];
  [s.view setNeedsLayout];
  [w layoutIfNeeded];
  NEAR(list.view.bounds.size.width, 250, 0, "a width of the app's own");
  UIViewController *other = page(@"Other");
  [s showDetailViewController:other sender:nil];
  until(^{ return (BOOL)(other.viewIfLoaded.window != nil); });
  CHECK(!detail.view.window && s.viewControllers.count == 2 && s.viewControllers[1] == other, "other details", "no");
  s.preferredDisplayMode = UISplitViewControllerDisplayModeSecondaryOnly;
  until(^{ return (BOOL)(list.view.window == nil); });
  CHECK(!list.view.window && other.view.frame.size.width == all.width, "without the list", "%g",
        other.view.frame.size.width);
  SAME(d.log, @[ @"mode 1" ], "the delegate hears of it");
  s.preferredDisplayMode = UISplitViewControllerDisplayModeOneOverSecondary;
  until(^{ return (BOOL)(list.view.window != nil); });
  CHECK(list.view.window && other.view.frame.size.width == all.width, "the list over the details", "%g",
        other.view.frame.size.width);

  UISplitViewController *c = [[UISplitViewController alloc] initWithStyle:UISplitViewControllerStyleTripleColumn];
  UIViewController *one = page(@"One"), *two = page(@"Two"), *three = page(@"Three");
  [c setViewController:one forColumn:UISplitViewControllerColumnPrimary];
  [c setViewController:two forColumn:UISplitViewControllerColumnSupplementary];
  [c setViewController:three forColumn:UISplitViewControllerColumnSecondary];
  c.preferredDisplayMode = UISplitViewControllerDisplayModeTwoBesideSecondary;
  w.rootViewController = c;
  until(^{ return (BOOL)(one.view.window && two.view.window && three.view.window); });
  CHECK(one.view.window && two.view.window && three.view.window, "three columns", "no");
  CHECK(one.navigationController && two.navigationController && one.navigationController != two.navigationController &&
            [c viewControllerForColumn:UISplitViewControllerColumnPrimary] == one,
        "each has a navigation controller", "no");
  [c hideColumn:UISplitViewControllerColumnPrimary];
  until(^{ return (BOOL)(one.view.window == nil); });
  CHECK(!one.view.window && two.view.window && c.displayMode == UISplitViewControllerDisplayModeOneBesideSecondary,
        "one less", "%ld", (long)c.displayMode);
}

void split(UIWindow *w) {
  if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) tablet(w);
  else phone(w);
}

UIViewController *splitDemo(void) {
  UISplitViewController *s = [[UISplitViewController alloc] initWithStyle:UISplitViewControllerStyleDoubleColumn];
  UITableViewController *list = [[UITableViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
  static List *rows;
  rows = [List list:@[ @[ @"Alpha", @"Beta", @"Gamma" ] ]];
  list.tableView.dataSource = rows;
  list.title = @"Letters";
  UIViewController *detail = page(@"Letter");
  UILabel *l = [[UILabel alloc] init];
  l.text = @"Nothing chosen";
  l.translatesAutoresizingMaskIntoConstraints = NO;
  [detail.view addSubview:l];
  [l.centerXAnchor constraintEqualToAnchor:detail.view.centerXAnchor].active = YES;
  [l.centerYAnchor constraintEqualToAnchor:detail.view.centerYAnchor].active = YES;
  [s setViewController:list forColumn:UISplitViewControllerColumnPrimary];
  [s setViewController:detail forColumn:UISplitViewControllerColumnSecondary];
  return s;
}
