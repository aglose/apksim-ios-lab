#import "check.h"

@interface Scrolled : NSObject <UIScrollViewDelegate>
@property(strong, nonatomic) UIView *zoomed;
@property(nonatomic) int scrolls;
@end
@implementation Scrolled
- (void)scrollViewDidScroll:(UIScrollView *)s { _scrolls++; }
- (void)scrollViewDidEndScrollingAnimation:(UIScrollView *)s { [Calls add:@"ended"]; }
- (UIView *)viewForZoomingInScrollView:(UIScrollView *)s { return _zoomed; }
- (void)scrollViewDidZoom:(UIScrollView *)s { [Calls add:@"zoom"]; }
@end

void scrolling(void) {
  UIScrollView *s = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 100, 300, 400)];
  CHECK(s.clipsToBounds && s.scrollEnabled && s.bounces && !s.pagingEnabled && !s.alwaysBounceVertical &&
            s.delaysContentTouches,
        "defaults", "wrong");
  CHECK(s.minimumZoomScale == 1 && s.maximumZoomScale == 1 && s.zoomScale == 1 && s.showsVerticalScrollIndicator,
        "zoom defaults", "wrong");
  NEAR(s.decelerationRate, 0.998, 1e-9, "decelerationRate");
  Scrolled *d = [Scrolled new];
  s.delegate = d;
  [stage addSubview:s];
  s.contentSize = CGSizeMake(300, 2000);
  s.contentOffset = CGPointMake(0, 50);
  CHECK(d.scrolls == 1 && s.bounds.origin.y == 50, "the offset is the origin of the bounds", "%d %g", d.scrolls,
        s.bounds.origin.y);
  s.contentOffset = CGPointMake(0, 5000);
  CHECK(s.contentOffset.y == 5000, "setContentOffset: is not limited", "%g", s.contentOffset.y);
  s.contentOffset = CGPointZero;
  d.scrolls = 0;
  [s setContentOffset:CGPointMake(0, 600) animated:YES];
  CHECK(s.contentOffset.y < 600, "animated scrolling takes time", "%g", s.contentOffset.y);
  CHECK(spinUntil(^{ return (BOOL)(s.contentOffset.y == 600); }) && d.scrolls >= 1, "it gets there", "%g %d",
        s.contentOffset.y, d.scrolls);
  spin(0.02);
  SAME([Calls take], @"ended", "scrollViewDidEndScrollingAnimation:");
  [s scrollRectToVisible:CGRectMake(0, 100, 10, 50) animated:NO];
  NEAR(s.contentOffset.y, 100, 0, "scrollRectToVisible: upwards");
  [s scrollRectToVisible:CGRectMake(0, 700, 10, 50) animated:NO];
  NEAR(s.contentOffset.y, 350, 0, "scrollRectToVisible: downwards");
  [s scrollRectToVisible:CGRectMake(0, 400, 10, 50) animated:NO];
  NEAR(s.contentOffset.y, 350, 0, "scrollRectToVisible: of what is visible");
  s.contentInset = UIEdgeInsetsMake(10, 0, 20, 0);
  UIEdgeInsets a = s.adjustedContentInset;
  CHECK(a.top == 10 && a.bottom == 20, "adjustedContentInset away from the edges", "%g %g", a.top, a.bottom);

  UIScrollView *full = [[UIScrollView alloc] initWithFrame:stage.bounds];
  full.contentSize = CGSizeMake(393, 3000);
  [stage addSubview:full];
  [stage layoutIfNeeded];
  a = full.adjustedContentInset;
  CHECK(a.top == 59 && a.bottom == 34 && full.contentInset.top == 0, "the safe area is added", "%g %g", a.top,
        a.bottom);
  NEAR(full.contentOffset.y, -59, 0, "content starts below the status bar");
  full.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
  CHECK(full.adjustedContentInset.top == 0, "UIScrollViewContentInsetAdjustmentNever", "%g",
        full.adjustedContentInset.top);
  [full removeFromSuperview];

  UIView *page = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 400)];
  s.contentInset = UIEdgeInsetsZero;
  s.contentOffset = CGPointZero;
  s.contentSize = page.bounds.size;
  [s addSubview:page];
  d.zoomed = page;
  s.maximumZoomScale = 3;
  s.minimumZoomScale = 0.5;
  [Calls take];
  s.zoomScale = 2;
  CHECK(s.zoomScale == 2 && page.transform.a == 2 && s.contentSize.width == 600 && s.contentSize.height == 800,
        "zoomScale", "%g %g", page.transform.a, s.contentSize.width);
  CHECK([[Calls take] hasPrefix:@"zoom"], "scrollViewDidZoom:", "not called");
  RECT(page.frame, 0, 0, 600, 800, "the zoomed view stays in the corner");
  s.zoomScale = 9;
  NEAR(s.zoomScale, 3, 0, "maximumZoomScale");
  [s zoomToRect:CGRectMake(100, 100, 150, 200) animated:NO];
  NEAR(s.zoomScale, 2, 1e-6, "zoomToRect:");
  POINT(s.contentOffset, 200, 200, "offset of zoomToRect:");
}
