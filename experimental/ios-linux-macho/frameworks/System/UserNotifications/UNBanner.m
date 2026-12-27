#import "UN_Private.h"

// Seconds a banner stays, as on iOS.
static const double kStay = 5;

@interface ApxBannerWindow : ApxSystemWindow
@end
@implementation ApxBannerWindow {
 @package
  BOOL _typing;
}
- (BOOL)canBecomeKeyWindow { return _typing; }
@end

@interface ApxBannerController : UIViewController
@end
@implementation ApxBannerController {
 @package
  UNNotification *_notification;
  UNNotificationCategory *_category;
  void (^_chosen)(NSString *, NSString *);
  UIView *_panel;
  UITextField *_field;
  UNTextInputNotificationAction *_reply;
  BOOL _expanded;
}
static ApxBannerWindow *gWindow;
static NSTimer *gTimer;

static UILabel *label(NSString *text, UIFont *font, UIColor *color, NSInteger lines) {
  if (!text.length) return nil;
  UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
  l.text = text;
  l.font = font;
  l.textColor = color;
  l.numberOfLines = lines;
  return l;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = nil;
  [self _apxBuild];
  [_panel addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_apxTapped)]];
  UISwipeGestureRecognizer *up = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(_apxSwiped)];
  up.direction = UISwipeGestureRecognizerDirectionUp;
  [_panel addGestureRecognizer:up];
  UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(_apxExpand)];
  down.direction = UISwipeGestureRecognizerDirectionDown;
  [_panel addGestureRecognizer:down];
  [_panel addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(_apxHeld:)]];
}
- (void)_apxBuild {
  if (!_panel) {
    _panel = [[UIView alloc] initWithFrame:CGRectZero];
    _panel.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    _panel.layer.cornerRadius = 22;
    _panel.layer.borderWidth = 0.5;
    _panel.layer.borderColor = UIColor.separatorColor.CGColor;
    _panel.clipsToBounds = YES;
    [self.view addSubview:_panel];
  }
  for (UIView *v in _panel.subviews) [v removeFromSuperview];
  CGSize screen = [UIScreen mainScreen].bounds.size;
  double width = MIN(screen.width - 16, 408), x = 14, y = 12, inner = width - 28;
  UNNotificationContent *c = _notification.request.content;
  UIFont *bold = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold], *plain = [UIFont systemFontOfSize:15];
  UIImage *icon = [UIImage imageNamed:@"AppIcon"] ?: [UIImage imageNamed:@"AppIcon60x60"];
  UIImageView *picture = [[UIImageView alloc] initWithFrame:CGRectMake(x, y + 4, 38, 38)];
  picture.image = icon;
  picture.backgroundColor = icon ? nil : UIColor.systemGray4Color;
  picture.layer.cornerRadius = 9;
  picture.clipsToBounds = YES;
  [_panel addSubview:picture];
  UILabel *when = label(@"now", [UIFont systemFontOfSize:13], UIColor.secondaryLabelColor, 1);
  [when sizeToFit];
  when.frame = CGRectMake(width - 14 - when.bounds.size.width, y, when.bounds.size.width, when.bounds.size.height);
  [_panel addSubview:when];
  double tx = x + 48, tw = inner - 48, top = y;
  NSMutableArray<UILabel *> *lines = [NSMutableArray array];
  UILabel *l;
  if ((l = label(c.title.length ? c.title : ApxAppName(), bold, UIColor.labelColor, 1))) [lines addObject:l];
  if ((l = label(c.subtitle, bold, UIColor.labelColor, 1))) [lines addObject:l];
  if ((l = label(c.body, plain, UIColor.labelColor, _expanded ? 0 : 4))) [lines addObject:l];
  for (UILabel *one in lines) {
    double w = one == lines[0] ? tw - when.bounds.size.width - 8 : tw;
    CGSize s = [one sizeThatFits:CGSizeMake(w, 1e4)];
    one.frame = CGRectMake(tx, y, w, ceil(s.height));
    y += ceil(s.height) + 1;
    [_panel addSubview:one];
  }
  y = MAX(y, top + 46) + 12;
  if (_expanded && !_reply) {
    for (UNNotificationAction *a in _category.actions) {
      UIView *line = [[UIView alloc] initWithFrame:CGRectMake(0, y, width, 0.5)];
      line.backgroundColor = UIColor.separatorColor;
      [_panel addSubview:line];
      UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
      [b setTitle:a.title forState:UIControlStateNormal];
      if (a.options & UNNotificationActionOptionDestructive)
        [b setTitleColor:UIColor.systemRedColor forState:UIControlStateNormal];
      b.frame = CGRectMake(0, y, width, 48);
      b.tag = [_category.actions indexOfObjectIdenticalTo:a];
      [b addTarget:self action:@selector(_apxAction:) forControlEvents:UIControlEventTouchUpInside];
      [_panel addSubview:b];
      y += 48;
    }
  }
  if (_reply) {
    UIButton *send = [UIButton buttonWithType:UIButtonTypeSystem];
    [send setTitle:_reply.textInputButtonTitle.length ? _reply.textInputButtonTitle : @"Send"
          forState:UIControlStateNormal];
    [send sizeToFit];
    double w = send.bounds.size.width + 16;
    send.frame = CGRectMake(width - w - 6, y, w, 36);
    [send addTarget:self action:@selector(_apxSend) forControlEvents:UIControlEventTouchUpInside];
    _field = [[UITextField alloc] initWithFrame:CGRectMake(14, y, width - w - 24, 36)];
    _field.borderStyle = UITextBorderStyleRoundedRect;
    _field.placeholder = _reply.textInputPlaceholder;
    [_panel addSubview:_field];
    [_panel addSubview:send];
    y += 48;
  }
  _panel.frame = CGRectMake(0, 0, width, y);
}
- (void)_apxFit {  // the window covers only the banner, so that the app gets every other touch
  CGSize screen = [UIScreen mainScreen].bounds.size;
  double top = MAX(8, UIApplication.sharedApplication.windows.firstObject.safeAreaInsets.top);
  CGSize s = _panel.bounds.size;
  gWindow.frame = CGRectMake((screen.width - s.width) / 2, top, s.width, s.height);
}
- (void)_apxTapped {
  if (!_reply) [self _apxChoose:UNNotificationDefaultActionIdentifier text:nil];
}
- (void)_apxSwiped { ApxBannerWithdraw(nil); }
- (void)_apxHeld:(UIGestureRecognizer *)g {
  if (g.state == UIGestureRecognizerStateBegan) [self _apxExpand];
}
- (void)_apxExpand {
  if (_expanded) return;
  _expanded = YES;
  [gTimer invalidate];  // an expanded one stays
  [self _apxBuild];
  [self _apxFit];
}
- (void)_apxAction:(UIButton *)b {
  UNNotificationAction *a = _category.actions[b.tag];
  if (![a isKindOfClass:[UNTextInputNotificationAction class]]) {
    [self _apxChoose:a.identifier text:nil];
    return;
  }
  _reply = (UNTextInputNotificationAction *)a;
  [self _apxBuild];
  [self _apxFit];
  gWindow->_typing = YES;
  [gWindow makeKeyWindow];
  [_field becomeFirstResponder];
}
- (void)_apxSend { [self _apxChoose:_reply.identifier text:_field.text ?: @""]; }
- (void)_apxChoose:(NSString *)action text:(NSString *)text {
  void (^chosen)(NSString *, NSString *) = _chosen;
  ApxBannerWithdraw(nil);
  chosen(action, text);
}
@end

void ApxBannerWithdraw(NSArray<NSString *> *identifiers) {
  ApxBannerController *c = (ApxBannerController *)gWindow.rootViewController;
  if (!c || (identifiers && ![identifiers containsObject:c->_notification.request.identifier])) return;
  [gTimer invalidate];
  gTimer = nil;
  [gWindow endEditing:YES];  // a hidden window does not take the keyboard with it
  ApxBannerWindow *old = gWindow;
  gWindow = nil;
  old.userInteractionEnabled = NO;
  [UIView animateWithDuration:0.25
      animations:^{ old.transform = CGAffineTransformMakeTranslation(0, -CGRectGetMaxY(old.frame)); }
      completion:^(BOOL finished) { old.hidden = YES; }];
}
void ApxBannerShow(UNNotification *notification, UNNotificationCategory *category,
                   void (^chosen)(NSString *, NSString *)) {
  [gTimer invalidate];
  [gWindow endEditing:YES];
  gWindow.hidden = YES;  // a new one takes the old one's place
  ApxBannerController *c = [ApxBannerController new];
  c->_notification = notification;
  c->_category = category;
  c->_chosen = [chosen copy];
  gWindow = [[ApxBannerWindow alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
  gWindow.rootViewController = c;
  [c view];
  [c _apxFit];
  gWindow.hidden = NO;
  ApxBannerWindow *shown = gWindow;
  shown.transform = CGAffineTransformMakeTranslation(0, -CGRectGetMaxY(shown.frame));
  [UIView animateWithDuration:0.3 animations:^{ shown.transform = CGAffineTransformIdentity; }];
  gTimer = [NSTimer timerWithTimeInterval:kStay repeats:NO block:^(NSTimer *t) { ApxBannerWithdraw(nil); }];
  [[NSRunLoop mainRunLoop] addTimer:gTimer forMode:NSRunLoopCommonModes];
}
