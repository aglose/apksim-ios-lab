#import "Bars_Private.h"

__attribute__((objc_runtime_name("UITabBarButton"))) @interface ApxTabButton : UIControl
@property(nonatomic, weak) UITabBarItem *item;
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UILabel *title, *badge;
@end
@implementation ApxTabButton
- (BOOL)_apxActsOnTap { return YES; }
- (BOOL)isAccessibilityElement { return YES; }
- (NSString *)accessibilityLabel { return _item.accessibilityLabel ?: _item.title; }
- (NSString *)accessibilityValue { return _item.badgeValue; }
- (NSString *)accessibilityIdentifier { return _item.accessibilityIdentifier; }
- (UIAccessibilityTraits)accessibilityTraits {
  return UIAccessibilityTraitButton | (self.selected ? UIAccessibilityTraitSelected : 0) |
         (self.enabled ? 0 : UIAccessibilityTraitNotEnabled);
}
@end

@interface UITabBar () <ApxBar>
@end
@implementation UITabBar {
  NSArray<UITabBarItem *> *_all;
  NSMutableArray<ApxTabButton *> *_buttons;
  ApxBarBackground *_backgroundView;
  __weak UITabBarItem *_chosen;
  BOOL _notUnder;  // no content under it: the scroll edge appearance
}
@dynamic tintColor;
- (void)_apxSetUp {
  _translucent = YES;
  _standardAppearance = [[UITabBarAppearance alloc] init];
  _backgroundView = [[ApxBarBackground alloc] initWithFrame:CGRectZero];
  _buttons = [NSMutableArray array];
  [self addSubview:_backgroundView];
}
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) [self _apxSetUp];
  return self;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  if ((self = [super initWithCoder:c])) {
    [self _apxSetUp];
    self.items = [c decodeObjectForKey:@"UIItems"];
    self.selectedItem = [c decodeObjectForKey:@"UISelectedItem"];
  }
  return self;
}
- (NSArray<UITabBarItem *> *)items { return _all; }
- (void)setItems:(NSArray<UITabBarItem *> *)items { [self setItems:items animated:NO]; }
- (void)setItems:(NSArray<UITabBarItem *> *)items animated:(BOOL)animated {
  for (UITabBarItem *old in _all)
    if (![items containsObject:old]) old->_owner = nil;
  _all = [items copy];
  for (UITabBarItem *i in _all) i->_owner = self;
  UITabBarItem *chosen = _chosen;
  if (chosen && ![_all containsObject:chosen]) _chosen = nil;
  while (_buttons.count > _all.count) {
    [_buttons.lastObject removeFromSuperview];
    [_buttons removeLastObject];
  }
  while (_buttons.count < _all.count) {
    ApxTabButton *b = [[ApxTabButton alloc] initWithFrame:CGRectZero];
    b.icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    b.icon.contentMode = UIViewContentModeCenter;
    b.title = [[UILabel alloc] initWithFrame:CGRectZero];
    b.title.textAlignment = NSTextAlignmentCenter;
    [b addSubview:b.icon];
    [b addSubview:b.title];
    [b addTarget:self action:@selector(_apxTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:b];
    [_buttons addObject:b];
  }
  [self setNeedsLayout];
}
- (UITabBarItem *)selectedItem { return _chosen; }
- (void)setSelectedItem:(UITabBarItem *)item {
  _chosen = item;
  [self setNeedsLayout];
}
- (void)_apxTapped:(ApxTabButton *)button {
  UITabBarItem *item = button.item;
  if (!item) return;
  id<UITabBarDelegate> d = _delegate;
  if (![self._apxController isKindOfClass:[UITabBarController class]]) self.selectedItem = item;
  if ([d respondsToSelector:@selector(tabBar:didSelectItem:)]) [d tabBar:self didSelectItem:item];
}
- (UIViewController *)_apxController { return self.superview._apxViewController; }
- (UIView *)_apxButtonOf:(UITabBarItem *)item {
  NSUInteger i = [_all indexOfObjectIdenticalTo:item];
  return i < _buttons.count ? _buttons[i] : nil;
}
- (void)_apxItemsChanged { [self setNeedsLayout]; }
- (void)_apxChanged { [self setNeedsLayout]; }
- (void)_apxSetScrolledUnder:(BOOL)under {
  if (under == !_notUnder) return;
  _notUnder = !under;
  [self setNeedsLayout];
}

#define CHANGE(type, setter, ivar) \
  -(void)setter : (type)value {    \
    ivar = value;                  \
    [self _apxChanged];            \
  }
CHANGE(UIColor *, setBarTintColor, _barTintColor)
CHANGE(UIColor *, setUnselectedItemTintColor, _unselectedItemTintColor)
CHANGE(UIImage *, setBackgroundImage, _backgroundImage)
CHANGE(UIImage *, setShadowImage, _shadowImage)
CHANGE(UIBarStyle, setBarStyle, _barStyle)
CHANGE(BOOL, setTranslucent, _translucent)
CHANGE(UITabBarAppearance *, setScrollEdgeAppearance, _scrollEdgeAppearance)
- (void)setStandardAppearance:(UITabBarAppearance *)appearance {
  _standardAppearance = appearance ?: [[UITabBarAppearance alloc] init];
  [self setNeedsLayout];
}
- (void)tintColorDidChange {
  [super tintColorDidChange];
  [self setNeedsLayout];
}
- (CGSize)sizeThatFits:(CGSize)size {
  double w = size.width > 0 && size.width < 1e6 ? size.width : self.superview.bounds.size.width;
  return CGSizeMake(w, 49 + self.window.safeAreaInsets.bottom);
}
- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 49); }

- (UITabBarAppearance *)_apxAppearance {
  UITabBarAppearance *a = _standardAppearance;
  if (_notUnder) {
    a = _scrollEdgeAppearance;
    if (a) return a;
    a = [_standardAppearance copy];
    [a configureWithTransparentBackground];
  }
  if (!_barTintColor && !_backgroundImage && !_shadowImage && _barStyle == UIBarStyleDefault) return a;
  a = [a copy];
  if (_barStyle != UIBarStyleDefault && !_notUnder) a.backgroundEffect = nil, a.backgroundColor = UIColor.blackColor;
  if (_barTintColor && !_notUnder) a.backgroundEffect = nil, a.backgroundColor = _barTintColor;
  if (_backgroundImage) a.backgroundEffect = nil, a.backgroundImage = _backgroundImage;
  if (_shadowImage) a.shadowColor = nil, a.shadowImage = _shadowImage.size.width > 0 ? _shadowImage : nil;
  return a;
}
- (void)layoutSubviews {
  [super layoutSubviews];
  CGRect b = self.bounds;
  UITabBarAppearance *look = [self _apxAppearance];
  _backgroundView.frame = b;
  [_backgroundView showAppearance:look hairlineAtBottom:NO];
  [self sendSubviewToBack:_backgroundView];
  NSUInteger n = _buttons.count;
  if (!n) return;
  double w = b.size.width / n;
  BOOL rtl = apx_right_to_left(self);
  UITabBarItem *chosen = _chosen;
  for (NSUInteger i = 0; i < n; i++) {
    ApxTabButton *button = _buttons[i];
    UITabBarItem *item = _all[i];
    BOOL on = item == chosen;
    apx_apply_item_appearance(item, self);
    button.item = item;
    button.selected = on;
    button.enabled = item.enabled;
    button.frame = CGRectMake(round((rtl ? n - 1 - i : i) * w) + 2, 1, round(w) - 4, 48);
    UITabBarItemStateAppearance *state =
        on ? look.stackedLayoutAppearance.selected : look.stackedLayoutAppearance.normal;
    UIColor *tint = on ? self.tintColor : (_unselectedItemTintColor ?: UIColor.secondaryLabelColor);
    if (!item.enabled) tint = UIColor.tertiaryLabelColor;
    button.icon.tintColor = state.iconColor ?: tint;
    button.icon.image = on && item.selectedImage ? item.selectedImage : item.image;
    NSMutableDictionary *text = [NSMutableDictionary dictionary];
    text[NSFontAttributeName] = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    text[NSForegroundColorAttributeName] = tint;
    [text addEntriesFromDictionary:state.titleTextAttributes ?: @{}];
    [text addEntriesFromDictionary:[item titleTextAttributesForState:on ? UIControlStateSelected : UIControlStateNormal]
                                       ?: @{}];
    button.title.attributedText =
        item.title.length ? [[NSAttributedString alloc] initWithString:item.title attributes:text] : nil;
    CGRect inside = button.bounds;
    CGSize title = button.title.intrinsicContentSize;
    UIOffset shift = item.titlePositionAdjustment;
    BOOL both = item.title.length > 0;
    button.icon.frame =
        UIEdgeInsetsInsetRect(CGRectMake(0, both ? 3 : 5, inside.size.width, both ? 30 : 38), item.imageInsets);
    button.title.frame = CGRectMake(shift.horizontal, apx_pixel(41 - title.height / 2 + shift.vertical),
                                    inside.size.width, title.height);
    [self _apxBadge:button look:state];
  }
}
- (void)_apxBadge:(ApxTabButton *)button look:(UITabBarItemStateAppearance *)look {
  NSString *value = button.item.badgeValue;
  if (!value) {
    [button.badge removeFromSuperview];
    button.badge = nil;
    return;
  }
  if (!button.badge) {
    button.badge = [[UILabel alloc] initWithFrame:CGRectZero];
    button.badge.font = [UIFont systemFontOfSize:13];
    button.badge.textAlignment = NSTextAlignmentCenter;
    button.badge.clipsToBounds = YES;
    button.badge.layer.cornerRadius = 9;
    [button addSubview:button.badge];
  }
  button.badge.textColor = UIColor.whiteColor;
  button.badge.backgroundColor = button.item.badgeColor ?: look.badgeBackgroundColor ?: UIColor.systemRedColor;
  button.badge.text = value;
  double w = MAX(18, button.badge.intrinsicContentSize.width + 10);
  button.badge.frame = CGRectMake(CGRectGetMidX(button.bounds) + 4, 2, w, 18);
}
@end
