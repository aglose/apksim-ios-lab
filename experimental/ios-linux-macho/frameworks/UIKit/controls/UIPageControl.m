#import "Controls_Private.h"

@implementation UIPageControl {
  NSMutableArray<UIImageView *> *_dots;
  NSMutableDictionary<NSNumber *, UIImage *> *_images;
  UIImage *_pageImage, *_currentPageImage;  // only key-value coding sets these two: it was the way before iOS 14
}
- (BOOL)_apxActsOnTap { return YES; }
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    _dots = [NSMutableArray array];
    _allowsContinuousInteraction = YES;
  }
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    _dots = [NSMutableArray array];
    _allowsContinuousInteraction = YES;
    self.numberOfPages = [c decodeIntegerForKey:@"UINumberOfPages"];
    self.currentPage = [c decodeIntegerForKey:@"UICurrentPage"];
    _hidesForSinglePage = [c decodeBoolForKey:@"UIHidesForSinglePage"];
  }
  return self;
}
- (void)setNumberOfPages:(NSInteger)count {
  _numberOfPages = MAX(0, count);
  if (_currentPage >= _numberOfPages) _currentPage = MAX(0, _numberOfPages - 1);
  while ((NSInteger)_dots.count > _numberOfPages) {
    [_dots.lastObject removeFromSuperview];
    [_dots removeLastObject];
  }
  while ((NSInteger)_dots.count < _numberOfPages) {
    UIImageView *d = [[UIImageView alloc] initWithFrame:CGRectZero];
    d.contentMode = UIViewContentModeCenter;
    [self addSubview:d];
    [_dots addObject:d];
  }
  apx_invalidate_content(self);
  [self setNeedsLayout];
}
- (void)setCurrentPage:(NSInteger)page {
  _currentPage = MAX(0, MIN(page, _numberOfPages - 1));
  [self setNeedsLayout];
}
#define LOOK(type, setter, ivar) \
  -(void)setter : (type)value {  \
    ivar = value;                \
    [self setNeedsLayout];       \
  }
LOOK(UIColor *, setPageIndicatorTintColor, _pageIndicatorTintColor)
LOOK(UIColor *, setCurrentPageIndicatorTintColor, _currentPageIndicatorTintColor)
LOOK(UIImage *, setPreferredIndicatorImage, _preferredIndicatorImage)
LOOK(BOOL, setHidesForSinglePage, _hidesForSinglePage)
- (void)updateCurrentPageDisplay { [self setNeedsLayout]; }
- (CGSize)sizeForNumberOfPages:(NSInteger)count {
  if (count <= 0) return CGSizeZero;
  return CGSizeMake(count * 8 + (count - 1) * 9 + 32, 26);
}
- (CGSize)intrinsicContentSize {
  return _numberOfPages < 1 || (_hidesForSinglePage && _numberOfPages < 2) ? CGSizeZero
                                                                           : [self sizeForNumberOfPages:_numberOfPages];
}
- (CGSize)sizeThatFits:(CGSize)size { return self.intrinsicContentSize; }
- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect b = self.bounds;
  double pitch = 17, x = (b.size.width - (_numberOfPages * pitch - 9)) / 2, y = b.size.height / 2;
  BOOL hide = _hidesForSinglePage && _numberOfPages < 2, rtl = apx_right_to_left(self);
  for (NSInteger i = 0; i < _numberOfPages; i++) {
    UIImageView *d = _dots[(NSUInteger)i];
    BOOL on = i == _currentPage;
    double at = rtl ? b.size.width - x - i * pitch - 8 : x + i * pitch;
    UIColor *color = on ? (_currentPageIndicatorTintColor ?: UIColor.whiteColor)
                        : (_pageIndicatorTintColor ?: [UIColor colorWithWhite:1 alpha:0.3]);
    if (!_currentPageIndicatorTintColor && !_pageIndicatorTintColor &&
        _backgroundStyle == UIPageControlBackgroundStyleProminent)
      color = on ? UIColor.labelColor : UIColor.tertiaryLabelColor;
    d.hidden = hide;
    d.frame = CGRectMake(at, y - 4, 8, 8);
    UIImage *own = on ? _currentPageImage : _pageImage;
    d.image = own ?: _images[@(i)] ?: _preferredIndicatorImage;
    d.tintColor = color;
    d.backgroundColor = d.image ? nil : color;
    d.layer.cornerRadius = d.image ? 0 : 4;
  }
}
// A tap right of the current dot goes on, left of it back.
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
  if (!touch || !CGRectContainsPoint(CGRectInset(self.bounds, -10, -10), [touch locationInView:self]) || !_dots.count)
    return;
  double x = [touch locationInView:self].x, now = _dots[(NSUInteger)_currentPage].center.x;
  if (_dots.count == 1) return;
  BOOL on = (x > now) != apx_right_to_left(self);
  NSInteger to = MAX(0, MIN(_numberOfPages - 1, _currentPage + (on ? 1 : -1)));
  if (to == _currentPage) return;
  _currentPage = to;
  _interactionState = UIPageControlInteractionStateDiscrete;
  if (!_defersCurrentPageDisplay) [self setNeedsLayout];
  apx_send_value_changed(self);
  _interactionState = UIPageControlInteractionStateNone;
}
- (BOOL)isAccessibilityElement { return YES; }
- (UIAccessibilityTraits)accessibilityTraits { return [super accessibilityTraits] | UIAccessibilityTraitAdjustable; }
- (NSString *)accessibilityValue {
  return [NSString stringWithFormat:@"page %ld of %ld", (long)_currentPage + 1, (long)_numberOfPages];
}
- (void)accessibilityIncrement {
  self.currentPage++;
  apx_send_value_changed(self);
}
- (void)accessibilityDecrement {
  self.currentPage--;
  apx_send_value_changed(self);
}
- (void)setIndicatorImage:(UIImage *)image forPage:(NSInteger)page {
  if (!_images) _images = [NSMutableDictionary dictionary];
  if (image) _images[@(page)] = image;
  else [_images removeObjectForKey:@(page)];
  [self setNeedsLayout];
}
- (UIImage *)indicatorImageForPage:(NSInteger)page { return _images[@(page)]; }
@end
