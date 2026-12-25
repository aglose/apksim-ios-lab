// Menus of buttons, bar items and long presses: a list over the window, whose rows are ordinary views for touches.
#import "Controls_Private.h"

@interface UIMenuElement (ApxLoad)
- (void)_apxLoad:(void (^)(NSArray<UIMenuElement *> *))done;
@end
@interface UIContextMenuConfiguration (ApxMenu)
- (UIMenu *)_apxMenu;
@end

@interface ApxMenuRow : UIControl
@property(nonatomic, strong) UIMenuElement *element;
@end
@implementation ApxMenuRow
- (BOOL)_apxActsOnTap { return YES; }
- (void)setHighlighted:(BOOL)on {
  [super setHighlighted:on];
  self.backgroundColor = on ? UIColor.tertiarySystemFillColor : nil;
}
- (BOOL)isAccessibilityElement { return YES; }
- (NSString *)accessibilityLabel { return _element.title; }
- (UIAccessibilityTraits)accessibilityTraits {
  BOOL on = [_element isKindOfClass:[UIAction class]] && ((UIAction *)_element).state == UIMenuElementStateOn;
  return UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0) |
         (self.enabled ? 0 : UIAccessibilityTraitNotEnabled);
}
@end

@interface ApxMenuPopup : UIView
@end
@implementation ApxMenuPopup {
  UIView *_panel;
  UIScrollView *_scroll;
  NSMutableArray<UIMenu *> *_path;
  CGRect _from;
  id _source;
  void (^_chosen)(UIAction *);
}
- (instancetype)initWithMenu:(UIMenu *)menu
                      source:(UIView *)source
                        from:(CGRect)from
                      chosen:(void (^)(UIAction *))chosen {
  UIWindow *window = source.window;
  if ((self = [super initWithFrame:window.bounds])) {
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _path = [NSMutableArray arrayWithObject:menu];
    _source = source;
    _from = from;
    _chosen = [chosen copy];
    // Of the part of the screen that the source is in. Its own semanticContentAttribute is about where it puts its picture and title.
    UITraitEnvironmentLayoutDirection direction = source.traitCollection.layoutDirection;
    if (self.traitCollection.layoutDirection != direction) ApxViewSetDirection(self, direction);
    _panel = [[UIView alloc] initWithFrame:CGRectZero];
    _panel.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
      return [UIColor colorWithWhite:t.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.15 : 0.97 alpha:0.98];
    }];
    _panel.layer.cornerRadius = 13;
    _panel.clipsToBounds = YES;
    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [_panel addSubview:_scroll];
    [self addSubview:_panel];
    [window addSubview:self];
    [self _apxFill];
  }
  return self;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  if (!CGRectContainsPoint(_panel.frame, [touches.anyObject locationInView:self])) [self _apxClose];
}
- (void)_apxClose {
  UIView *source = _source;
  if ([source isKindOfClass:[UIControl class]] && [source respondsToSelector:@selector(_apxMenuClosed)])
    [(id)source _apxMenuClosed];
  [UIView animateWithDuration:0.15
      animations:^{
        self.alpha = 0;
      }
      completion:^(BOOL done) {
        [self removeFromSuperview];
      }];
  self.userInteractionEnabled = NO;
}
- (void)_apxMenuClosed {}

- (void)_apxCollect:(UIMenu *)menu into:(NSMutableArray *)rows {
  for (UIMenuElement *e in menu.children) {
    if ([e isKindOfClass:[UIAction class]] && ((UIAction *)e).attributes & UIMenuElementAttributesHidden) continue;
    if ([e isKindOfClass:[UIMenu class]] && ((UIMenu *)e).options & UIMenuOptionsDisplayInline) {
      if (rows.count && rows.lastObject != NSNull.null) [rows addObject:NSNull.null];
      [self _apxCollect:(UIMenu *)e into:rows];
      [rows addObject:NSNull.null];
    } else if ([e isKindOfClass:[UIDeferredMenuElement class]]) {
      __block BOOL now = YES;
      __weak ApxMenuPopup *weak = self;
      [e _apxLoad:^(NSArray<UIMenuElement *> *elements) {
        if (now) return (void)[self _apxCollect:[UIMenu menuWithChildren:elements] into:rows];
        dispatch_async(dispatch_get_main_queue(), ^{
          ApxMenuPopup *p = weak;
          if (!p || !p.superview) return;
          UIMenu *shown = p->_path.lastObject;
          NSMutableArray *all = [shown.children mutableCopy];
          NSUInteger at = [all indexOfObjectIdenticalTo:e];
          if (at == NSNotFound) return;
          [all replaceObjectsInRange:NSMakeRange(at, 1) withObjectsFromArray:elements];
          p->_path[p->_path.count - 1] = [shown menuByReplacingChildren:all];
          [p _apxFill];
        });
      }];
      now = NO;
    } else {
      [rows addObject:e];
    }
  }
}
- (void)_apxFill {
  for (UIView *v in _scroll.subviews) [v removeFromSuperview];
  UIMenu *menu = _path.lastObject;
  NSMutableArray *rows = [NSMutableArray array];
  [self _apxCollect:menu into:rows];
  while (rows.lastObject == NSNull.null) [rows removeLastObject];
  double w = 250, y = 0;
  BOOL rtl = apx_right_to_left(self);
  BOOL marks = NO;
  for (id e in rows) marks |= [e isKindOfClass:[UIAction class]] && ((UIAction *)e).state != UIMenuElementStateOff;
  if (menu.title.length) {
    UILabel *head = [self _apxText:menu.title style:UIFontTextStyleFootnote color:UIColor.secondaryLabelColor
                                at:CGRectMake(16, 0, w - 32, 30)];
    [_scroll addSubview:head];
    y = CGRectGetMaxY(head.frame);
  }
  for (NSUInteger i = 0; i < rows.count; i++) {
    id e = rows[i];
    if (e == NSNull.null) {
      UIView *gap = [[UIView alloc] initWithFrame:CGRectMake(0, y, w, 8)];
      gap.backgroundColor = UIColor.tertiarySystemFillColor;
      [_scroll addSubview:gap];
      y += 8;
      continue;
    }
    y += [self _apxAddRow:e at:y width:w marks:marks line:i + 1 < rows.count && rows[i + 1] != NSNull.null];
  }
  if (rtl)
    for (UIView *row in _scroll.subviews)  // the marks are on the right then, and the pictures on the left
      for (UIView *v in [row isKindOfClass:[ApxMenuRow class]] ? row.subviews : @[ row ])
        v.frame = CGRectOffset(v.frame, w - CGRectGetMaxX(v.frame) - v.frame.origin.x, 0);
  _scroll.contentSize = CGSizeMake(w, y);
  [self _apxPlace:CGSizeMake(w, y)];
}
// As high as its lines are at the text size of the user, and at least as `r`.
// UNDOCUMENTED: into how many lines a long title goes: here all of it is shown.
- (UILabel *)_apxText:(NSString *)text style:(UIFontTextStyle)style color:(UIColor *)color at:(CGRect)r {
  UILabel *l = [[UILabel alloc] initWithFrame:r];
  l.text = text;
  l.font = [UIFont preferredFontForTextStyle:style compatibleWithTraitCollection:self.traitCollection];
  l.textColor = color;
  l.numberOfLines = 0;
  r.size.height = MAX(r.size.height, [l sizeThatFits:CGSizeMake(r.size.width, 1e5)].height);
  l.frame = r;
  return l;
}
- (double)_apxAddRow:(UIMenuElement *)e at:(double)y width:(double)w marks:(BOOL)marks line:(BOOL)line {
  UIAction *action = [e isKindOfClass:[UIAction class]] ? (UIAction *)e : nil;
  BOOL off = action.attributes & UIMenuElementAttributesDisabled,
       red = action.attributes & UIMenuElementAttributesDestructive;
  UIColor *color = off ? UIColor.tertiaryLabelColor : red ? UIColor.systemRedColor : UIColor.labelColor;
  double left = marks ? 34 : 16;
  ApxMenuRow *row = [[ApxMenuRow alloc] initWithFrame:CGRectZero];
  row.element = e;
  row.enabled = !off;
  [row addTarget:self action:@selector(_apxTapped:) forControlEvents:UIControlEventTouchUpInside];
  UILabel *title = [self _apxText:e.title style:UIFontTextStyleBody color:color
                               at:CGRectMake(left, e.subtitle.length ? 9 : 11, w - left - 48, 22)];
  [row addSubview:title];
  double h = CGRectGetMaxY(title.frame) + 11;
  if (e.subtitle.length) {
    UILabel *more = [self _apxText:e.subtitle style:UIFontTextStyleFootnote color:UIColor.secondaryLabelColor
                                at:CGRectMake(left, CGRectGetMaxY(title.frame), w - left - 48, 18)];
    [row addSubview:more];
    h = CGRectGetMaxY(more.frame) + 9;
  }
  row.frame = CGRectMake(0, y, w, h);
  UIImage *image = action ? action.image : e.image ?: apx_glyph(ApxGlyphChevronForward, 14);
  if (image) {
    UIImageView *v = [[UIImageView alloc] initWithFrame:CGRectMake(w - 44, (h - 28) / 2, 28, 28)];
    v.contentMode = UIViewContentModeScaleAspectFit;
    if (image.size.width <= 28 && image.size.height <= 28) v.contentMode = UIViewContentModeCenter;
    v.image = image;
    v.tintColor = color;
    [row addSubview:v];
  }
  if (action.state != UIMenuElementStateOff) {
    UIImageView *v = [[UIImageView alloc] initWithFrame:CGRectMake(10, (h - 18) / 2, 18, 18)];
    v.image = apx_glyph(action.state == UIMenuElementStateOn ? ApxGlyphCheck : ApxGlyphMinus, 14);
    v.contentMode = UIViewContentModeCenter;
    v.tintColor = color;
    [row addSubview:v];
  }
  if (line) {
    UIView *under = [[UIView alloc] initWithFrame:CGRectMake(0, h - 0.5, w, 0.5)];
    under.backgroundColor = UIColor.separatorColor;
    under.userInteractionEnabled = NO;
    [row addSubview:under];
  }
  [_scroll addSubview:row];
  return h;
}
- (void)_apxPlace:(CGSize)size {
  CGRect room = CGRectInset(UIEdgeInsetsInsetRect(self.bounds, self.superview.safeAreaInsets), 8, 8);
  double under = CGRectGetMaxY(room) - CGRectGetMaxY(_from) - 8, over = _from.origin.y - room.origin.y - 8;
  BOOL below = under >= size.height || under >= over;
  double h = MIN(size.height, MAX(88, below ? under : over));
  double x = CGRectGetMidX(_from) < CGRectGetMidX(room) ? _from.origin.x : CGRectGetMaxX(_from) - size.width;
  // UNDOCUMENTED: a menu of something short in the middle of the screen, such as the title in a bar, is in the middle.
  if (_from.size.width < size.width && fabs(CGRectGetMidX(_from) - CGRectGetMidX(room)) < 20)
    x = CGRectGetMidX(_from) - size.width / 2;
  x = MAX(room.origin.x, MIN(x, CGRectGetMaxX(room) - size.width));
  _panel.frame = CGRectMake(x, below ? CGRectGetMaxY(_from) + 8 : _from.origin.y - 8 - h, size.width, h);
  _scroll.frame = _panel.bounds;
  _scroll.contentOffset = CGPointZero;
}
- (void)_apxTapped:(ApxMenuRow *)row {
  UIMenuElement *e = row.element;
  if ([e isKindOfClass:[UIMenu class]]) {
    [_path addObject:(UIMenu *)e];
    [self _apxFill];
    return;
  }
  if (![e isKindOfClass:[UIAction class]]) return;
  UIAction *action = (UIAction *)e;
  UIMenu *menu = _path.lastObject;
  if (menu.options & UIMenuOptionsSingleSelection)
    for (UIMenuElement *other in menu.children)
      if ([other isKindOfClass:[UIAction class]])
        ((UIAction *)other).state = other == e ? UIMenuElementStateOn : UIMenuElementStateOff;
  void (^chosen)(UIAction *) = _chosen;
  id source = _source;
  if (!(action.attributes & UIMenuElementAttributesKeepsMenuPresented)) [self _apxClose];
  if (chosen) chosen(action);
  [action _apxPerformWithSender:source];
}
@end

void apx_show_menu(UIMenu *menu, UIView *source, void (^chosen)(UIAction *)) {
  if (!menu || !source.window) return;
  [source.window endEditing:NO];
  (void)[[ApxMenuPopup alloc] initWithMenu:menu
                                    source:source
                                      from:[source convertRect:source.bounds toView:nil]
                                    chosen:chosen];
}

// ---- Long presses ----

@implementation UIView (ApxMenu)
- (CGRect)_apxMenuPlace:(CGPoint)p {
  BOOL small = self.bounds.size.height < self.window.bounds.size.height / 2;
  return small ? self.bounds : CGRectMake(p.x, p.y, 0, 0);
}
@end

@interface UIContextMenuInteraction (ApxPress) <UIGestureRecognizerDelegate>
@end

@implementation UIContextMenuInteraction {
  UIContextMenuConfiguration *_next;
  UILongPressGestureRecognizer *_press;
  __weak ApxMenuPopup *_shown;
}
- (instancetype)initWithDelegate:(id<UIContextMenuInteractionDelegate>)delegate {
  if ((self = [super init])) _delegate = delegate;
  return self;
}
- (void)willMoveToView:(UIView *)view {
  if (_press) [_press.view removeGestureRecognizer:_press];
  _press = nil;
}
- (void)didMoveToView:(UIView *)view {
  _view = view;
  if (!view) return;
  _press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(_apxPressed:)];
  _press.delegate = self;
  [view addGestureRecognizer:_press];
}
// As documented, without a configuration it does not begin, and leaves the touch to an interaction further in or out.
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)press {
  UIView *view = _view;
  if (!view.window) return NO;
  _next = [_delegate contextMenuInteraction:self configurationForMenuAtLocation:[press locationInView:view]];
  return _next != nil;
}
- (void)_apxPressed:(UILongPressGestureRecognizer *)press {
  UIView *view = _view;
  if (press.state != UIGestureRecognizerStateBegan || !view.window) return;
  CGPoint p = [press locationInView:view];
  UIMenu *menu = [_next _apxMenu];
  _next = nil;
  if (!menu) return;  // one with a preview alone, which is not shown here: the press is over with it, and is no tap
  ApxMenuPopup *popup = [[ApxMenuPopup alloc] initWithMenu:menu
                                                    source:view
                                                      from:[view convertRect:[view _apxMenuPlace:p] toView:nil]
                                                    chosen:nil];
  _shown = popup;
}
- (void)dismissMenu { [_shown _apxClose]; }
@end
