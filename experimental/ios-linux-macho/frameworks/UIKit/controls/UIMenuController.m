// The edit menu that an app shows itself: the standard actions and its own items that somebody in the responder chain takes.
#import "Table_Private.h"
#include <objc/message.h>

UIResponder *ApxFirstResponder(void);

NSNotificationName const UIMenuControllerWillShowMenuNotification = @"UIMenuControllerWillShowMenuNotification",
                         UIMenuControllerDidShowMenuNotification = @"UIMenuControllerDidShowMenuNotification",
                         UIMenuControllerWillHideMenuNotification = @"UIMenuControllerWillHideMenuNotification",
                         UIMenuControllerDidHideMenuNotification = @"UIMenuControllerDidHideMenuNotification",
                         UIMenuControllerMenuFrameDidChangeNotification = @"UIMenuControllerMenuFrameDidChangeNotification";

@implementation UIMenuItem
- (instancetype)init { return [self initWithTitle:@"" action:NULL]; }
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action {
  if ((self = [super init])) {
    _title = [title copy];
    _action = action;
  }
  return self;
}
@end

static const double kBar = 44, kGap = 8;

// The bar with the items; those that do not fit are on further pages behind an arrow.
@interface ApxMenuBar : UIView
@property(nonatomic, copy) void (^missed)(void);  // a touch elsewhere, which its view gets all the same
@end
@implementation ApxMenuBar {
  NSArray<UIButton *> *_buttons;
  NSUInteger _first;
}
- (instancetype)initWithItems:(NSArray<UIMenuItem *> *)items target:(id)target action:(SEL)action {
  if ((self = [super initWithFrame:CGRectZero])) {
    self.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
      return [UIColor colorWithWhite:t.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.17 : 0.99 alpha:1];
    }];
    self.layer.cornerRadius = 12;
    self.layer.shadowOpacity = 0.2f;
    self.layer.shadowRadius = 12;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    NSMutableArray *all = [NSMutableArray array];
    for (UIMenuItem *i in items) {
      UIButton *b = [self _apxButton:i.title];
      b.tag = (NSInteger)all.count;
      [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
      [all addObject:b];
    }
    _buttons = all;
  }
  return self;
}
- (UIButton *)_apxButton:(NSString *)title {
  UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
  [b setTitle:title forState:UIControlStateNormal];
  [b setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
  [b setTitleColor:UIColor.secondaryLabelColor forState:UIControlStateHighlighted];
  b.titleLabel.font = [UIFont systemFontOfSize:15];
  return b;
}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:p withEvent:event];
  if (!hit && event && _missed) dispatch_async(dispatch_get_main_queue(), _missed);
  return hit;
}
// Fills the bar from an item on, and says how wide it is.
- (double)_apxFill:(double)most {
  for (UIView *v in self.subviews.copy) [v removeFromSuperview];
  double x = 0;
  NSUInteger i = _first;
  for (; i < _buttons.count; i++) {
    double w = ceil([_buttons[i] sizeThatFits:CGSizeMake(1000, kBar)].width) + 28;
    double more = i + 1 < _buttons.count ? 36 : 0;
    if (i > _first && x + w + more > most) break;
    [self _apxAdd:_buttons[i] at:&x width:MIN(w, most - more)];
  }
  if (i < _buttons.count || _first) {
    BOOL rest = i < _buttons.count;
    UIButton *b = [self _apxButton:rest ? @"\u203a" : @"\u2039"];
    b.accessibilityLabel = rest ? @"Show more items" : @"Show first items";
    [b addAction:[UIAction actionWithHandler:^(UIAction *a) {
        self->_first = rest ? i : 0;
        [self _apxPlace];
      }] forControlEvents:UIControlEventTouchUpInside];
    [self _apxAdd:b at:&x width:36];
  }
  return x;
}
- (void)_apxAdd:(UIButton *)b at:(double *)x width:(double)w {
  if (*x > 0) {
    UIView *line = [[UIView alloc] initWithFrame:CGRectMake(*x, 0, 1 / UIScreen.mainScreen.scale, kBar)];
    line.backgroundColor = UIColor.separatorColor;
    [self addSubview:line];
  }
  b.frame = CGRectMake(*x, 0, w, kBar);
  [self addSubview:b];
  *x += w;
}
- (void)_apxPlace {
  CGRect old = self.frame;
  double w = [self _apxFill:self.superview.bounds.size.width - 2 * kGap];
  self.frame = CGRectMake(MIN(old.origin.x, self.superview.bounds.size.width - kGap - w), old.origin.y, w, kBar);
}
- (void)_apxPlaceAt:(CGRect)target direction:(UIMenuControllerArrowDirection)direction {
  CGRect all = UIEdgeInsetsInsetRect(self.superview.bounds, self.superview.safeAreaInsets);
  double w = [self _apxFill:all.size.width - 2 * kGap];
  double x = CGRectGetMidX(target) - w / 2, over = CGRectGetMinY(target) - kGap - kBar, under = CGRectGetMaxY(target) + kGap;
  BOOL below = direction == UIMenuControllerArrowUp || (direction != UIMenuControllerArrowDown && over < CGRectGetMinY(all));
  double y = MIN(MAX(below ? under : over, CGRectGetMinY(all) + kGap), CGRectGetMaxY(all) - kGap - kBar);
  self.frame = CGRectMake(apx_pixel(MIN(MAX(x, all.origin.x + kGap), CGRectGetMaxX(all) - kGap - w)), apx_pixel(y), w, kBar);
}
@end

@interface UIMenuController ()
// A menu whose actions somebody else judges and runs: a table for its rows.
- (void)_apxShowFrom:(UIView *)view rect:(CGRect)rect can:(BOOL (^)(SEL))can perform:(void (^)(SEL))perform;
@end
@implementation UIMenuController {
  __weak UIView *_view;
  CGRect _rect;
  ApxMenuBar *_bar;
  NSArray<UIMenuItem *> *_shown;
  BOOL (^_can)(SEL);
  void (^_perform)(SEL);
}
+ (UIMenuController *)sharedMenuController {
  static UIMenuController *one;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ one = [[self alloc] init]; });
  return one;
}
- (BOOL)isMenuVisible { return _bar != nil; }
- (void)setMenuVisible:(BOOL)visible { [self setMenuVisible:visible animated:NO]; }
- (void)setTargetRect:(CGRect)rect inView:(UIView *)view {
  _rect = rect;
  _view = view;
  _can = nil;
  _perform = nil;
}
- (void)showMenuFromView:(UIView *)view rect:(CGRect)rect {
  [self setTargetRect:rect inView:view];
  [self setMenuVisible:YES animated:YES];
}
- (void)_apxShowFrom:(UIView *)view rect:(CGRect)rect can:(BOOL (^)(SEL))can perform:(void (^)(SEL))perform {
  [self setTargetRect:rect inView:view];
  _can = [can copy];
  _perform = [perform copy];
  [self setMenuVisible:YES animated:YES];
}
- (void)hideMenuFromView:(UIView *)view { if (view == _view) [self hideMenu]; }
- (void)hideMenu { [self setMenuVisible:NO animated:YES]; }
- (CGRect)menuFrame { return _bar ? [_bar.window convertRect:_bar.frame toWindow:nil] : CGRectZero; }

- (BOOL)_apxAllows:(SEL)action {
  if (_can) return _can(action);
  UIResponder *first = ApxFirstResponder() ?: _view;
  return [first targetForAction:action withSender:self] != nil;
}
- (NSArray<UIMenuItem *> *)_apxItems {
  NSMutableArray *out = [NSMutableArray array];
  static NSString *const titles[] = {@"Cut", @"Copy", @"Paste", @"Delete", @"Select", @"Select All"};
  const SEL actions[] = {@selector(cut:), @selector(copy:), @selector(paste:), @selector(delete:), @selector(select:), @selector(selectAll:)};
  for (int i = 0; i < 6; i++)
    if ([self _apxAllows:actions[i]]) [out addObject:[[UIMenuItem alloc] initWithTitle:apx_kit_string(titles[i]) action:actions[i]]];
  for (UIMenuItem *i in _menuItems)
    if (i.action && [self _apxAllows:i.action]) [out addObject:i];
  return out;
}
- (void)_apxSay:(NSNotificationName)name { [NSNotificationCenter.defaultCenter postNotificationName:name object:self]; }
- (void)setMenuVisible:(BOOL)visible animated:(BOOL)animated {
  if (!visible) {
    _can = nil, _perform = nil;  // they keep the table and its delegate
    if (!_bar) return;
    [self _apxSay:UIMenuControllerWillHideMenuNotification];
    [_bar removeFromSuperview];
    _bar = nil;
    [self _apxSay:UIMenuControllerDidHideMenuNotification];
    return;
  }
  UIWindow *window = _view.window;
  NSArray *items = window ? [self _apxItems] : nil;
  if (!items.count) return [self hideMenu];
  BOOL was = _bar != nil;
  if (!was) [self _apxSay:UIMenuControllerWillShowMenuNotification];
  [_bar removeFromSuperview];
  _shown = items;
  _bar = [[ApxMenuBar alloc] initWithItems:items target:self action:@selector(_apxChosen:)];
  _bar.missed = ^{ [UIMenuController.sharedMenuController hideMenu]; };
  [window addSubview:_bar];
  [_bar _apxPlaceAt:[_view convertRect:_rect toView:nil] direction:_arrowDirection];
  if (animated && !was) {
    _bar.alpha = 0;
    [UIView animateWithDuration:0.15 animations:^{ self->_bar.alpha = 1; }];
  }
  [self _apxSay:was ? UIMenuControllerMenuFrameDidChangeNotification : UIMenuControllerDidShowMenuNotification];
}
- (void)update { if (_bar) [self setMenuVisible:YES animated:NO]; }
- (void)_apxChosen:(UIButton *)button {
  SEL action = _shown[(NSUInteger)button.tag].action;
  void (^perform)(SEL) = _perform;
  UIView *view = _view;
  [self hideMenu];
  if (perform) return perform(action);
  UIResponder *first = ApxFirstResponder() ?: view;
  [UIApplication.sharedApplication sendAction:action to:[first targetForAction:action withSender:self] from:self forEvent:nil];
}
@end

// The menu of a row that iOS showed before there were context menus: the delegate judges, and the cell runs what it has a method for.
@implementation UITableView (ApxRowMenus)
- (void)_apxRowPressed:(UILongPressGestureRecognizer *)press {
  id<UITableViewDelegate> d = self.delegate;
  NSIndexPath *path = self.editing ? nil : [self indexPathForRowAtPoint:[press locationInView:self]];
  if (press.state != UIGestureRecognizerStateBegan || !path) return;
  if (![d respondsToSelector:@selector(tableView:canPerformAction:forRowAtIndexPath:withSender:)] ||
      ![d respondsToSelector:@selector(tableView:performAction:forRowAtIndexPath:withSender:)] ||
      ![d tableView:self shouldShowMenuForRowAtIndexPath:path])
    return;
  UITableViewCell *cell = [self cellForRowAtIndexPath:path];
  UIMenuController *menu = UIMenuController.sharedMenuController;
  [menu _apxShowFrom:self rect:[self rectForRowAtIndexPath:path] can:^BOOL(SEL action) {
    BOOL standard = action == @selector(cut:) || action == @selector(copy:) || action == @selector(paste:);
    return (standard || [cell respondsToSelector:action]) && [d tableView:self canPerformAction:action forRowAtIndexPath:path withSender:menu];
  } perform:^(SEL action) {
    if ([cell respondsToSelector:action]) ((void (*)(id, SEL, id))objc_msgSend)(cell, action, menu);
    else [d tableView:self performAction:action forRowAtIndexPath:path withSender:menu];
  }];
}
@end
