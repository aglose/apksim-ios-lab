#import "Bars_Private.h"

@implementation UINavigationItem {
  NSArray<UIBarButtonItem *> *_left, *_right;
}
- (instancetype)init { return [self initWithTitle:nil]; }
- (instancetype)initWithTitle:(NSString *)title {
  if ((self = [super init])) {
    _title = [title copy];
    _hidesSearchBarWhenScrolling = YES;
  }
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [self initWithTitle:[c decodeObjectForKey:@"UITitle"]])) {
    _prompt = [[c decodeObjectForKey:@"UIPrompt"] copy];
    _titleView = [c decodeObjectForKey:@"UITitleView"];
    _backBarButtonItem = [c decodeObjectForKey:@"UIBackBarButtonItem"];
    _hidesBackButton = [c decodeBoolForKey:@"UIHidesBackButton"];
    _largeTitleDisplayMode = [c decodeIntegerForKey:@"UILargeTitleDisplayMode"];
    id left = [c decodeObjectForKey:@"UILeftBarButtonItems"] ?: [c decodeObjectForKey:@"UILeftBarButtonItem"];
    id right = [c decodeObjectForKey:@"UIRightBarButtonItems"] ?: [c decodeObjectForKey:@"UIRightBarButtonItem"];
    if (left) _left = [left isKindOfClass:[NSArray class]] ? left : @[ left ];
    if (right) _right = [right isKindOfClass:[NSArray class]] ? right : @[ right ];
  }
  return self;
}
- (void)encodeWithCoder:(NSCoder *)c { apx_gap("-[UINavigationItem encodeWithCoder:]"); }
- (void)_apxChanged { [(id<ApxBar>)_bar _apxItemsChanged]; }
#define CHANGE(type, setter, ivar) \
  -(void)setter : (type)value {    \
    ivar = value;                  \
    [self _apxChanged];            \
  }
- (void)setTitle:(NSString *)title {
  if (title == _title || [title isEqualToString:_title]) return;
  _title = [title copy];
  [self _apxChanged];
}
- (void)setTitleView:(UIView *)view {
  if (view == _titleView) return;
  [_titleView removeFromSuperview];
  _titleView = view;
  [self _apxChanged];
}
CHANGE(NSString *, setPrompt, _prompt)
CHANGE(UIBarButtonItem *, setBackBarButtonItem, _backBarButtonItem)
CHANGE(NSString *, setBackButtonTitle, _backButtonTitle)
CHANGE(UIAction *, setBackAction, _backAction)
CHANGE(UINavigationItemBackButtonDisplayMode, setBackButtonDisplayMode, _backButtonDisplayMode)
CHANGE(BOOL, setLeftItemsSupplementBackButton, _leftItemsSupplementBackButton)
CHANGE(UINavigationItemLargeTitleDisplayMode, setLargeTitleDisplayMode, _largeTitleDisplayMode)
CHANGE(UISearchController *, setSearchController, _searchController)
CHANGE(UINavigationBarAppearance *, setStandardAppearance, _standardAppearance)
CHANGE(UINavigationBarAppearance *, setScrollEdgeAppearance, _scrollEdgeAppearance)
CHANGE(UINavigationBarAppearance *, setCompactAppearance, _compactAppearance)
CHANGE(UINavigationBarAppearance *, setCompactScrollEdgeAppearance, _compactScrollEdgeAppearance)
- (void)setHidesBackButton:(BOOL)hides { [self setHidesBackButton:hides animated:NO]; }
- (void)setHidesBackButton:(BOOL)hides animated:(BOOL)animated {
  _hidesBackButton = hides;
  [self _apxChanged];
}
- (void)_apxSet:(NSArray<UIBarButtonItem *> *__strong *)slot to:(NSArray<UIBarButtonItem *> *)items {
  for (UIBarButtonItem *old in *slot)
    if (![items containsObject:old]) [old.view removeFromSuperview], old->_owner = nil;
  *slot = [items copy];
  [self _apxChanged];
}
- (NSArray<UIBarButtonItem *> *)leftBarButtonItems { return _left; }
- (NSArray<UIBarButtonItem *> *)rightBarButtonItems { return _right; }
- (void)setLeftBarButtonItems:(NSArray<UIBarButtonItem *> *)items { [self _apxSet:&_left to:items]; }
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items { [self _apxSet:&_right to:items]; }
- (void)setLeftBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated {
  [self _apxSet:&_left to:items];
}
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated {
  [self _apxSet:&_right to:items];
}
- (UIBarButtonItem *)leftBarButtonItem { return _left.firstObject; }
- (UIBarButtonItem *)rightBarButtonItem { return _right.firstObject; }
- (void)setLeftBarButtonItem:(UIBarButtonItem *)item { [self setLeftBarButtonItem:item animated:NO]; }
- (void)setRightBarButtonItem:(UIBarButtonItem *)item { [self setRightBarButtonItem:item animated:NO]; }
- (void)setLeftBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated {
  [self _apxSet:&_left to:item ? @[ item ] : nil];
}
- (void)setRightBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated {
  [self _apxSet:&_right to:item ? @[ item ] : nil];
}
- (NSString *)description {
  return [NSString stringWithFormat:@"<%@: %p; title = '%@'>", [self class], self, _title ?: @""];
}
@end

@interface UINavigationBar () <ApxBar>
@end

@implementation _UINavigationBarContentView
- (void)layoutMarginsDidChange {
  [super layoutMarginsDidChange];
  [self.superview setNeedsLayout];
}
@end
@interface _UINavigationBarLargeTitleView : UIView
@end
@implementation _UINavigationBarLargeTitleView
@end

@implementation UINavigationBar {
  NSMutableArray<UINavigationItem *> *_items;
  _UIBarBackground *_backdrop;
  UILabel *_titleLabel, *_largeLabel, *_promptLabel;
  _UINavigationBarContentView *_content;
  double _side;  // the margin that the bar gave it
  UIView *_largeClip;
  UIButton *_back;
  UIBarButtonItem *_noBackItem;  // stands for the item that the app has not given, to take the appearance of items
  CGFloat _titleShift;
  void (^_backAction)(void);
  BOOL _scrolled, _inSheet, _searching;
  double _large;
  NSMutableDictionary *_images;
  NSMutableSet<UIView *> *_placed;
}
@dynamic tintColor;

- (void)_apxSetUp {
  _items = [NSMutableArray array];
  _translucent = YES;
  _standardAppearance = [[UINavigationBarAppearance alloc] init];
  _backdrop = [[_UIBarBackground alloc] initWithFrame:CGRectZero];
  [self addSubview:_backdrop];
  _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
  _titleLabel.textAlignment = NSTextAlignmentCenter;
  _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
  _content = [[_UINavigationBarContentView alloc] initWithFrame:CGRectZero];
  _content.insetsLayoutMarginsFromSafeArea = NO;
  [_content addSubview:_titleLabel];
  [self addSubview:_content];
  _large = -1;
  _placed = [NSMutableSet set];
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxSetUp];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    [self _apxSetUp];
    _barStyle = [c decodeIntegerForKey:@"UIBarStyle"];
    if ([c containsValueForKey:@"UIPrefersLargeTitles"])
      _prefersLargeTitles = [c decodeBoolForKey:@"UIPrefersLargeTitles"];
    self.items = [c decodeObjectForKey:@"UIItems"];
  }
  return self;
}
- (UIBarPosition)barPosition {
  id<UINavigationBarDelegate> d = _delegate;
  return [d respondsToSelector:@selector(positionForBar:)] ? [d positionForBar:self] : UIBarPositionTop;
}

// ---- Items ----

- (void)_apxItemsChanged {
  [self setNeedsLayout];
  UIView *up = self.superview;
  if ([up._apxViewController isKindOfClass:[UINavigationController class]]) [up setNeedsLayout];
}
- (NSArray<UINavigationItem *> *)items { return [_items copy]; }
- (void)setItems:(NSArray<UINavigationItem *> *)items { [self setItems:items animated:NO]; }
- (void)setItems:(NSArray<UINavigationItem *> *)items animated:(BOOL)animated {
  for (UINavigationItem *old in _items)
    if (![items containsObject:old]) old->_bar = nil;
  _items = [items mutableCopy] ?: [NSMutableArray array];
  for (UINavigationItem *i in _items) i->_bar = self;
  _large = -1;
  [self _apxItemsChanged];
}
// Private on iOS too: [bar setValue:@YES forKey:@"hidesShadow"] is the line below the bar gone.
- (void)_setHidesShadow:(BOOL)hides {
  _backdrop.hidesShadow = hides;
  [self setNeedsLayout];
}
- (BOOL)_hidesShadow { return _backdrop.hidesShadow; }
- (UIView *)_backgroundView { return _backdrop; }  // apps ask for it by this name, to fade it or to give it a height
- (UINavigationItem *)topItem { return _items.lastObject; }
- (UINavigationItem *)backItem { return _items.count > 1 ? _items[_items.count - 2] : nil; }
- (void)pushNavigationItem:(UINavigationItem *)item animated:(BOOL)animated {
  id<UINavigationBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(navigationBar:shouldPushItem:)] && ![d navigationBar:self shouldPushItem:item])
    return;
  [self setItems:[_items arrayByAddingObject:item] animated:animated];
  if ([d respondsToSelector:@selector(navigationBar:didPushItem:)]) [d navigationBar:self didPushItem:item];
}
- (UINavigationItem *)popNavigationItemAnimated:(BOOL)animated {
  UINavigationItem *item = _items.lastObject;
  if (!item) return nil;
  id<UINavigationBarDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(navigationBar:shouldPopItem:)] && ![d navigationBar:self shouldPopItem:item])
    return nil;
  [self setItems:[_items subarrayWithRange:NSMakeRange(0, _items.count - 1)] animated:animated];
  if ([d respondsToSelector:@selector(navigationBar:didPopItem:)]) [d navigationBar:self didPopItem:item];
  return item;
}
- (void)_apxSetBack:(void (^)(void))action { _backAction = [action copy]; }
- (void)_apxBackTapped {
  UIAction *own = self.topItem.backAction;
  if (own) return [own _apxPerformWithSender:_back];
  UIBarButtonItem *item = self.backItem.backBarButtonItem;
  if (item.action && item.target)
    return (void)[UIApplication.sharedApplication sendAction:item.action to:item.target from:item forEvent:nil];
  if (_backAction) _backAction();
  else [self popNavigationItemAnimated:YES];
}

// ---- Looks ----

- (void)_apxChanged { [self _apxItemsChanged]; }

CHANGE(UIBarStyle, setBarStyle, _barStyle)
CHANGE(BOOL, setTranslucent, _translucent)
CHANGE(UIColor *, setBarTintColor, _barTintColor)
CHANGE(UIImage *, setShadowImage, _shadowImage)
CHANGE(NSDictionary *, setTitleTextAttributes, _titleTextAttributes)
CHANGE(NSDictionary *, setLargeTitleTextAttributes, _largeTitleTextAttributes)
CHANGE(UIImage *, setBackIndicatorImage, _backIndicatorImage)
CHANGE(UINavigationBarAppearance *, setCompactAppearance, _compactAppearance)
CHANGE(UINavigationBarAppearance *, setScrollEdgeAppearance, _scrollEdgeAppearance)
CHANGE(UINavigationBarAppearance *, setCompactScrollEdgeAppearance, _compactScrollEdgeAppearance)
- (void)setStandardAppearance:(UINavigationBarAppearance *)appearance {
  _standardAppearance = appearance ?: [[UINavigationBarAppearance alloc] init];
  [self _apxItemsChanged];
}
- (void)setPrefersLargeTitles:(BOOL)prefers {
  _prefersLargeTitles = prefers;
  _large = -1;
  [self _apxItemsChanged];
}
- (void)setBackgroundImage:(UIImage *)image forBarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)metrics {
  if (!_images) _images = [NSMutableDictionary dictionary];
  if (image) _images[@(metrics)] = image;
  else [_images removeObjectForKey:@(metrics)];
  [self _apxItemsChanged];
}
- (UIImage *)backgroundImageForBarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)metrics {
  return _images[@(metrics)];
}
- (void)setBackgroundImage:(UIImage *)image forBarMetrics:(UIBarMetrics)metrics {
  [self setBackgroundImage:image forBarPosition:UIBarPositionAny barMetrics:metrics];
}
- (UIImage *)backgroundImageForBarMetrics:(UIBarMetrics)metrics { return _images[@(metrics)]; }
- (void)setTitleVerticalPositionAdjustment:(CGFloat)adjustment forBarMetrics:(UIBarMetrics)metrics {
  if (metrics != UIBarMetricsDefault || adjustment == _titleShift) return;
  _titleShift = adjustment;
  [self setNeedsLayout];
}
- (CGFloat)titleVerticalPositionAdjustmentForBarMetrics:(UIBarMetrics)metrics {
  return metrics == UIBarMetricsDefault ? _titleShift : 0;
}
// At the scroll edge the bar has no background unless the app gave it an appearance for there.
- (UINavigationBarAppearance *)_apxAppearance {
  UINavigationItem *item = self.topItem;
  UINavigationBarAppearance *standard = item.standardAppearance ?: _standardAppearance, *a = standard;
  if (!_scrolled) {
    a = item.scrollEdgeAppearance ?: _scrollEdgeAppearance;
    if (a) return a;
    a = [standard copy];
    [a configureWithTransparentBackground];
  }
  UIImage *image = _images[@(UIBarMetricsDefault)];
  if (!_barTintColor && !image && !_shadowImage && _barStyle == UIBarStyleDefault) return a;
  if (a == standard) a = [standard copy];
  if (_scrolled && _barTintColor) a.backgroundEffect = nil, a.backgroundColor = _barTintColor;
  if (_scrolled && !_barTintColor && _barStyle != UIBarStyleDefault)
    a.backgroundEffect = nil, a.backgroundColor = UIColor.blackColor;
  if (image) a.backgroundEffect = nil, a.backgroundImage = image;
  if (_shadowImage) a.shadowColor = nil, a.shadowImage = _shadowImage.size.width > 0 ? _shadowImage : nil;
  return a;
}

// ---- Large titles ----

- (double)_apxLargeTitleHeight {
  if (_searching || !_prefersLargeTitles || !_items.count ||
      self.window.bounds.size.width > self.window.bounds.size.height)
    return 0;
  NSInteger mode = UINavigationItemLargeTitleDisplayModeAlways;  // the first item's automatic mode shows it
  for (UINavigationItem *i in _items)
    if (i.largeTitleDisplayMode != UINavigationItemLargeTitleDisplayModeAutomatic) mode = i.largeTitleDisplayMode;
  return mode == UINavigationItemLargeTitleDisplayModeNever ? 0 : 52;
}
- (void)_apxSetScrolled:(BOOL)scrolled large:(double)height {
  if (scrolled == _scrolled && height == _large) return;
  _scrolled = scrolled;
  _large = height;
  [self setNeedsLayout];
}
- (BOOL)_apxInSheet { return _inSheet; }
- (void)set_apxInSheet:(BOOL)sheet { _inSheet = sheet; }
- (BOOL)_apxSearching { return _searching; }
- (void)set_apxSearching:(BOOL)searching {
  if (searching == _searching) return;
  _searching = searching;
  _large = -1;
  [self setNeedsLayout];
}
- (double)_apxRowHeight { return _searching ? 0 : (_inSheet ? 56 : 44) + (self.topItem.prompt.length ? 30 : 0); }
- (CGSize)sizeThatFits:(CGSize)size {
  double w = size.width > 0 && size.width < 1e6 ? size.width : self.superview.bounds.size.width;
  return CGSizeMake(w, [self _apxRowHeight] + (_large >= 0 ? _large : [self _apxLargeTitleHeight]));
}
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, [self sizeThatFits:CGSizeZero].height); }

// ---- Layout ----

- (NSString *)_apxBackTitle {
  UINavigationItem *back = self.backItem;
  UINavigationItemBackButtonDisplayMode mode = back.backButtonDisplayMode;
  if (mode == UINavigationItemBackButtonDisplayModeMinimal) return @"";
  if (mode == UINavigationItemBackButtonDisplayModeGeneric) return apx_kit_string(@"Back");
  NSString *own = back.backButtonTitle ?: back.backBarButtonItem.title;
  return own ?: back.title.length ? back.title : apx_kit_string(@"Back");
}
- (UIButton *)_apxBackButton:(UINavigationBarAppearance *)look room:(double)room {
  if (!_back) {
    _back = [UIButton buttonWithType:UIButtonTypeSystem];
    [_back addTarget:self action:@selector(_apxBackTapped) forControlEvents:UIControlEventTouchUpInside];
  }
  UIBarButtonItem *item = self.backItem.backBarButtonItem;
  if (!item) item = _noBackItem ?: (_noBackItem = [[UIBarButtonItem alloc] init]);
  apx_apply_item_appearance(item, self);
  item->_owner = self;  // hears of its changes
  UIImage *mark = look.backIndicatorImage ?: _backIndicatorImage ?: self.backItem.backBarButtonItem.image;
  if (!mark) mark = apx_glyph(ApxGlyphChevronBack, 19);
  [_back setImage:mark forState:UIControlStateNormal];
  NSString *full = [self _apxBackTitle];
  NSMutableDictionary *a = [NSMutableDictionary dictionary];
  a[NSFontAttributeName] = [UIFont systemFontOfSize:17];
  a[NSForegroundColorAttributeName] = item.tintColor ?: self.tintColor;
  [a addEntriesFromDictionary:look.backButtonAppearance.normal.titleTextAttributes ?: @{}];
  [a addEntriesFromDictionary:[item titleTextAttributesForState:UIControlStateNormal] ?: @{}];
  for (NSNumber *state in item->_backFills)
    [_back setBackgroundImage:item->_backFills[state] forState:state.unsignedIntegerValue];
  // The title can be moved; the usual reason to is to get it out of sight.
  UIOffset shift = item->_backShift;
  BOOL away = shift.horizontal <= -60 || fabs(shift.vertical) >= 44 || shift.horizontal >= 400;
  _back.titleEdgeInsets = away ? UIEdgeInsetsZero
                               : UIEdgeInsetsMake(shift.vertical, shift.horizontal, -shift.vertical, -shift.horizontal);
  for (NSString *title in @[ full, apx_kit_string(@"Back"), @"" ]) {
    if ((away || title.length > full.length) && title.length) continue;
    [_back setAttributedTitle:title.length ? [[NSAttributedString alloc] initWithString:title attributes:a] : nil
                     forState:UIControlStateNormal];
    if (_back.intrinsicContentSize.width <= room) break;
  }
  _back.accessibilityLabel = full.length ? full : apx_kit_string(@"Back");
  return _back;
}

- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect b = self.bounds;
  UINavigationItem *item = self.topItem;
  UINavigationBarAppearance *look = [self _apxAppearance];
  UIEdgeInsets safe = self.safeAreaInsets;
  // Right to left, everything is placed as from left to right in a bar seen in a mirror, and turned over at the end.
  BOOL rtl = apx_right_to_left(self);
  if (rtl) safe = UIEdgeInsetsMake(safe.top, safe.right, safe.bottom, safe.left);
  // The background reaches up under the status bar.
  CGPoint origin = [self convertPoint:CGPointZero toView:nil];
  double up = _inSheet                                                                                ? 0
              : self.window && self.barPosition != UIBarPositionAny && origin.y > 0 && origin.y <= 70 ? origin.y
                                                                                                      : 0;
  if (self.superview && ![self.superview._apxViewController isKindOfClass:[UINavigationController class]] &&
      self.barPosition != UIBarPositionTopAttached)
    up = 0;
  _backdrop.frame = CGRectMake(0, -up, b.size.width, b.size.height + up);
  [_backdrop showAppearance:look hairlineAtBottom:YES];
  [self sendSubviewToBack:_backdrop];

  double large = _large >= 0 ? _large : [self _apxLargeTitleHeight], full = [self _apxLargeTitleHeight];
  double prompt = item.prompt.length && !_searching ? 30 : 0, row = [self _apxRowHeight] - prompt;
  if (b.size.height < row) row = b.size.height;
  CGRect area = CGRectMake(safe.left, prompt, b.size.width - safe.left - safe.right, row);
  if (prompt && !_promptLabel) {
    _promptLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _promptLabel.font = [UIFont systemFontOfSize:12];
    _promptLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_promptLabel];
  }
  _promptLabel.text = item.prompt;
  double side = apx_side_margin(b.size.width);
  _promptLabel.frame = CGRectMake(side, 6, b.size.width - 2 * side, prompt ? 18 : 0);

  _content.frame = CGRectMake(0, 0, b.size.width, CGRectGetMaxY(area));
  if (side != _side) _content.layoutMargins = UIEdgeInsetsMake(0, side, 0, side), _side = side;
  UIEdgeInsets margins = _content.layoutMargins;
  if (rtl) margins = UIEdgeInsetsMake(margins.top, margins.right, margins.bottom, margins.left);

  // Out of sight while the user searches, the items keep their size: views that fit themselves to their content would insist on it.
  CGRect items = area;
  if (_searching) items.size.height = 44;
  NSMutableSet<UIView *> *now = [NSMutableSet set];
  double left = CGRectGetMinX(area) + margins.left, right = CGRectGetMaxX(area) - margins.right;
  NSArray<UIBarButtonItem *> *lefts = item.leftBarButtonItems, *rights = item.rightBarButtonItems;
  right = apx_place_items(self, _content, rights, look.buttonAppearance, look.doneButtonAppearance, right, YES, items);
  BOOL back = _items.count > 1 && !item.hidesBackButton && (!lefts.count || item.leftItemsSupplementBackButton);
  if (back) {
    double title_width = MIN([self _apxTitleWidth:look], area.size.width / 2);
    UIButton *button = [self _apxBackButton:look room:MAX(44, (area.size.width - title_width) / 2 - 8)];
    CGSize size = button.intrinsicContentSize;
    button.frame = CGRectMake(CGRectGetMinX(area) + 8, CGRectGetMidY(area) - 22, MAX(size.width, 44), 44);
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    button.titleEdgeInsets = rtl ? UIEdgeInsetsMake(0, -2, 0, 2) : UIEdgeInsetsMake(0, 2, 0, -2);
    if (button.superview != _content) [_content addSubview:button];
    [now addObject:button];
    left = CGRectGetMaxX(button.frame) + 8;
  }
  left = apx_place_items(self, _content, lefts, look.buttonAppearance, look.doneButtonAppearance, left, NO, items);
  for (UIBarButtonItem *i in lefts ?: @[]) if (i.view) [now addObject:i.view];
  for (UIBarButtonItem *i in rights ?: @[]) if (i.view) [now addObject:i.view];

  // The title is centred in the bar unless that would touch a button.
  BOOL inline_title = full <= 0 || large < 26;
  UIView *title = item.titleView;
  if (title) {
    CGSize size = title.bounds.size;
    if ([title isKindOfClass:[UISearchBar class]]) {  // fills what the buttons leave
      size = CGSizeMake(right - left, title.intrinsicContentSize.height);
    } else if (!title.translatesAutoresizingMaskIntoConstraints || size.width <= 0) {
      CGSize fit = [title systemLayoutSizeFittingSize:UILayoutFittingCompressedSize], own = title.intrinsicContentSize;
      size = CGSizeMake(MAX(fit.width, own.width), MAX(fit.height, own.height));
    }
    size.width = MIN(size.width, MAX(0, right - left - 16)), size.height = MIN(size.height, row);
    double x = MAX(left + 8, MIN(CGRectGetMidX(area) - size.width / 2, right - 8 - size.width));
    title.bounds = CGRectMake(0, 0, size.width, size.height);
    title.center = CGPointMake(apx_pixel(x + size.width / 2), apx_pixel(CGRectGetMidY(area)));
    if (title.superview != _content) [_content addSubview:title];
    [now addObject:title];
    title.alpha = inline_title ? 1 : 0;
  } else {
    [self _apxStyle:_titleLabel
               text:item.title
               font:apx_title_font()
         attributes:@[ _titleTextAttributes ?: @{}, look.titleTextAttributes ?: @{} ]];
    double w = MIN(_titleLabel.intrinsicContentSize.width, MAX(0, right - left - 12));
    double x = MAX(left + 6, MIN(CGRectGetMidX(area) - w / 2, right - 6 - w)),
           h = _titleLabel.intrinsicContentSize.height;
    _titleLabel.frame = CGRectMake(apx_pixel(x), apx_pixel(CGRectGetMidY(area) - h / 2 + _titleShift), w, h);
    _titleLabel.alpha = inline_title ? 1 : 0;
  }
  _titleLabel.hidden = title != nil || !item.title.length || !inline_title;

  if (full > 0 && !_largeLabel) {
    _largeClip = [[_UINavigationBarLargeTitleView alloc] initWithFrame:CGRectZero];
    _largeClip.clipsToBounds = YES;
    _largeClip.userInteractionEnabled = NO;
    _largeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _largeLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    [_largeClip addSubview:_largeLabel];
    [self insertSubview:_largeClip belowSubview:_content];
  }
  if (_largeLabel) {
    [self _apxStyle:_largeLabel text:item.title font:[UIFont systemFontOfSize:34 weight:UIFontWeightBold]
         attributes:@[ _largeTitleTextAttributes ?: @{}, look.largeTitleTextAttributes ?: @{} ]];
    double top = CGRectGetMaxY(area);
    // A navigation controller's bar is taller than row and title where a search field stands under them.
    _largeClip.frame = CGRectMake(0, top, b.size.width, _large >= 0 ? _large : MAX(0, b.size.height - top));
    _largeLabel.frame =
        CGRectMake(safe.left + side, _largeClip.bounds.size.height - 49, b.size.width - safe.left - safe.right - 2 * side, 41);
    _largeClip.hidden = full <= 0 || large < 26 || !item.title.length;
  }
  if (rtl) {
    for (UIView *view in now) view.center = CGPointMake(b.size.width - view.center.x, view.center.y);
    _titleLabel.center = CGPointMake(b.size.width - _titleLabel.center.x, _titleLabel.center.y);
    _largeLabel.center = CGPointMake(b.size.width - _largeLabel.center.x, _largeLabel.center.y);
  }
  for (UIView *view in _placed)
    if (![now containsObject:view] && view.superview == _content) [view removeFromSuperview];
  _placed = now;
  for (UIView *view in now)
    if (view != title) view.alpha = _searching ? 0 : 1;
  if (_searching) title.alpha = _titleLabel.alpha = 0;
}
- (double)_apxTitleWidth:(UINavigationBarAppearance *)look {
  if (self.topItem.titleView) return self.topItem.titleView.bounds.size.width;
  NSString *title = self.topItem.title;
  return title.length ? [title sizeWithAttributes:@{NSFontAttributeName : apx_title_font()}].width : 0;
}
- (void)_apxStyle:(UILabel *)label
             text:(NSString *)text
             font:(UIFont *)font
       attributes:(NSArray<NSDictionary *> *)more {
  NSMutableDictionary *a = [NSMutableDictionary dictionary];
  a[NSFontAttributeName] = font;
  a[NSForegroundColorAttributeName] = _barStyle == UIBarStyleDefault ? UIColor.labelColor : UIColor.whiteColor;
  for (NSDictionary *d in more) [a addEntriesFromDictionary:d];
  NSAttributedString *s = [[NSAttributedString alloc] initWithString:text ?: @"" attributes:a];
  if (![label.attributedText isEqual:s]) label.attributedText = s;
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:point withEvent:event];
  return hit == _backdrop || hit == _content ? self : hit;
}
@end
