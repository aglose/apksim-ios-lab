// Pages and their dots.
#import "check.h"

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

void lifecycle(UIWindow *w) {
  pages(w);
}
