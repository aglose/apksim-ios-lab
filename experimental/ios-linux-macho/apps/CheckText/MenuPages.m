#import "Pages.h"

// Text of the app's own that can be copied, as chat bubbles do it: a long press asks for the edit menu.
@interface CTTag : UILabel
@end
@implementation CTTag
- (BOOL)canBecomeFirstResponder { return YES; }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
  return action == @selector(copy:) || action == @selector(flag:);
}
- (void)copy:(id)sender {
  UIPasteboard.generalPasteboard.string = self.text;
  event(@"copied, %@", UIMenuController.sharedMenuController.menuVisible ? @"visible" : @"hidden");
}
- (void)flag:(id)sender { event(@"flagged"); }
- (void)pressed:(UILongPressGestureRecognizer *)press {
  if (press.state != UIGestureRecognizerStateBegan) return;
  [self becomeFirstResponder];
  UIMenuController *menu = UIMenuController.sharedMenuController;
  menu.menuItems = @[
    [[UIMenuItem alloc] initWithTitle:@"Flag" action:@selector(flag:)],
    [[UIMenuItem alloc] initWithTitle:@"Nobody does this" action:NSSelectorFromString(@"nobodyDoesThis:")]
  ];
  [menu setTargetRect:self.bounds inView:self];
  [menu setMenuVisible:YES animated:YES];
  CGRect frame = menu.menuFrame, own = [self convertRect:self.bounds toView:nil];
  event(@"%@",
        CGRectGetMaxY(frame) <= own.origin.y && CGRectGetWidth(frame) > 80 ? @"above" : NSStringFromCGRect(frame));
}
@end

@interface CTShouter : NSObject <UITextViewDelegate, UITextFieldDelegate>
@end
@implementation CTShouter
- (UIMenu *)textView:(UITextView *)v
    editMenuForTextInRange:(NSRange)range
          suggestedActions:(NSArray<UIMenuElement *> *)suggested {
  UIAction *shout = [UIAction actionWithTitle:@"Shout" image:nil identifier:nil handler:^(UIAction *a) {
    [v replaceRange:v.selectedTextRange withText:[v textInRange:v.selectedTextRange].uppercaseString];
  }];
  return [UIMenu menuWithChildren:[@[ shout ] arrayByAddingObjectsFromArray:suggested]];
}
@end

@implementation CTPagesController (Menu)
- (void)showMenu {
  static NSMutableArray *observers;  // the callbacks of a page come from the menu in the order it sends them
  if (!observers) {
    observers = [NSMutableArray array];
    for (NSString *name in @[ UIMenuControllerWillShowMenuNotification, UIMenuControllerDidHideMenuNotification ])
      [observers
          addObject:[NSNotificationCenter.defaultCenter
                        addObserverForName:name
                                    object:nil
                                     queue:nil
                                usingBlock:^(NSNotification *n) {
                                  if (((UIView *)self.page).subviews.count && self.page.subviews.lastObject.tag == 5)
                                    event([n.name isEqual:UIMenuControllerWillShowMenuNotification] ? @"show"
                                                                                                    : @"hide");
                                }]];
  }
  CTTag *tag = [[CTTag alloc] initWithFrame:CGRectMake(40, 110, 200, 40)];
  tag.text = @"A bubble";
  tag.backgroundColor = UIColor.systemYellowColor;
  tag.accessibilityIdentifier = @"bubble";
  tag.userInteractionEnabled = YES;
  [tag addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:tag action:@selector(pressed:)]];
  [self.page addSubview:tag];
  static CTShouter *shouter;
  shouter = [[CTShouter alloc] init];
  UITextView *v = [[UITextView alloc] initWithFrame:CGRectMake(20, 220, 300, 60)];
  v.font = [UIFont systemFontOfSize:20];
  v.text = @"words to say aloud";
  v.accessibilityIdentifier = @"words";
  v.delegate = shouter;
  [self.page addSubview:v];
  UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(20, 320, 300, 40)];
  f.borderStyle = UITextBorderStyleRoundedRect;
  f.accessibilityIdentifier = @"line";
  f.tag = 5;
  [self.page addSubview:f];
}
@end
