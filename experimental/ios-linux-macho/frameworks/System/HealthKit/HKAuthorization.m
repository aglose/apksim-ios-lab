// Asking for access: a sheet with a switch for each kind of data. The answers are permissions of the runner,
// "health/share/TYPE" and "health/read/TYPE", so that `permission grant health` answers for all of them.
#import "HK_Private.h"

static NSString *key(NSString *verb, HKObjectType *type) {
  return [NSString stringWithFormat:@"health/%@/%@", verb, type.identifier];
}
static NSArray<HKObjectType *> *sorted(NSArray<HKObjectType *> *types) {
  return [types sortedArrayUsingComparator:^NSComparisonResult(HKObjectType *a, HKObjectType *b) {
    return [[a _apxTitle] localizedCaseInsensitiveCompare:[b _apxTitle]];
  }];
}

@interface ApxHealthSheet : UITableViewController
@property (nonatomic) NSArray<HKObjectType *> *share, *read;
@property (nonatomic) NSMutableSet<NSString *> *on;
@property (nonatomic, copy) void (^done)(NSDictionary<NSString *, NSNumber *> *answers);
@end
@implementation ApxHealthSheet
- (void)viewDidLoad {
  [super viewDidLoad];
  self.title = @"Health Access";
  self.on = [NSMutableSet set];
  self.modalInPresentation = YES;  // it wants an answer
  self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Don’t Allow" style:UIBarButtonItemStylePlain
                                                                          target:self action:@selector(refuse)];
  self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Allow" style:UIBarButtonItemStyleDone
                                                                           target:self action:@selector(allow)];
  self.navigationItem.rightBarButtonItem.enabled = NO;
  UILabel *text = [[UILabel alloc] initWithFrame:CGRectInset(CGRectMake(0, 0, self.view.bounds.size.width, 70), 20, 10)];
  text.text = [NSString stringWithFormat:@"“%@” would like to access and update your Health data.", ApxAppName()];
  text.numberOfLines = 0;
  text.textAlignment = NSTextAlignmentCenter;
  text.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 70)];
  [header addSubview:text];
  self.tableView.tableHeaderView = header;
}
- (NSString *)keyAt:(NSIndexPath *)at {
  BOOL share = [self sharesIn:at.section];
  return key(share ? @"share" : @"read", (share ? self.share : self.read)[at.row]);
}
- (BOOL)sharesIn:(NSInteger)section { return section == 1 && self.share.count; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 1 + (self.share.count > 0) + (self.read.count > 0); }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
  return !s ? 1 : [self sharesIn:s] ? self.share.count : self.read.count;
}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
  return !s ? nil : [NSString stringWithFormat:@"Allow “%@” to %@", ApxAppName(), [self sharesIn:s] ? @"write" : @"read"];
}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
  if (!s) return nil;
  NSString *why = ApxUsage([self sharesIn:s] ? @"NSHealthUpdateUsageDescription" : @"NSHealthShareUsageDescription");
  return [@"App Explanation: " stringByAppendingString:why ?: @""];
}
- (NSUInteger)total { return self.share.count + self.read.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)at {
  UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
  if (!at.section) {
    cell.textLabel.text = self.on.count == [self total] ? @"Turn Off All" : @"Turn On All";
    cell.textLabel.textColor = t.tintColor;
    return cell;
  }
  cell.textLabel.text = [([self sharesIn:at.section] ? self.share : self.read)[at.row] _apxTitle];
  cell.selectionStyle = UITableViewCellSelectionStyleNone;
  UISwitch *s = [UISwitch new];
  s.on = [self.on containsObject:[self keyAt:at]];
  s.accessibilityLabel = cell.textLabel.text;
  [s addAction:[UIAction actionWithHandler:^(UIAction *a) { [self turn:[self keyAt:at] on:((UISwitch *)a.sender).on]; }]
      forControlEvents:UIControlEventValueChanged];
  cell.accessoryView = s;
  return cell;
}
- (void)turn:(NSString *)one on:(BOOL)on {
  if (on) [self.on addObject:one];
  else [self.on removeObject:one];
  self.navigationItem.rightBarButtonItem.enabled = self.on.count > 0;
  [self.tableView reloadRowsAtIndexPaths:@[ [NSIndexPath indexPathForRow:0 inSection:0] ] withRowAnimation:UITableViewRowAnimationNone];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)at {
  [t deselectRowAtIndexPath:at animated:YES];
  if (at.section) return;
  BOOL on = self.on.count < [self total];
  [self.on removeAllObjects];
  if (on) {
    for (HKObjectType *type in self.share) [self.on addObject:key(@"share", type)];
    for (HKObjectType *type in self.read) [self.on addObject:key(@"read", type)];
  }
  self.navigationItem.rightBarButtonItem.enabled = on;
  [t reloadData];
}
- (void)end {
  NSMutableDictionary *answers = [NSMutableDictionary dictionary];
  for (HKObjectType *type in self.share) answers[key(@"share", type)] = [self.on containsObject:key(@"share", type)] ? @1 : @-1;
  for (HKObjectType *type in self.read) answers[key(@"read", type)] = [self.on containsObject:key(@"read", type)] ? @1 : @-1;
  void (^done)(NSDictionary *) = self.done;
  [self.navigationController dismissViewControllerAnimated:YES completion:^{ done(answers); }];
}
- (void)allow { [self end]; }
- (void)refuse {
  [self.on removeAllObjects];
  [self end];
}
@end

static NSArray<HKObjectType *> *unanswered(NSString *verb, NSSet<HKObjectType *> *types) {  // those without an answer
  ApxHealthBegin();
  NSMutableArray *out = [NSMutableArray array];
  for (HKObjectType *t in types)
    if (!ApxPermission(key(verb, t))) [out addObject:t];
  return sorted(out);
}
static void check(NSSet<HKObjectType *> *types, NSString *usage, NSString *what) {
  for (HKObjectType *t in types)
    if ([t isKindOfClass:[HKCorrelationType class]])
      ApxHKRaise(@"Authorization to %@ the following types is disallowed: %@", what, t);
  if (types.count && !ApxUsage(usage).length)
    ApxHKRaise(@"%@ must be set in the app's Info.plist in order to request %@ authorization for the following types: %@", usage,
               what, [[types.allObjects valueForKey:@"identifier"] componentsJoinedByString:@", "]);
}

@implementation HKHealthStore (HKAuthorization)
- (void)getRequestStatusForAuthorizationToShareTypes:(NSSet<HKSampleType *> *)share readTypes:(NSSet<HKObjectType *> *)read
                                          completion:(void (^)(HKAuthorizationRequestStatus, NSError *))completion {
  check(share, @"NSHealthUpdateUsageDescription", @"share");
  check(read, @"NSHealthShareUsageDescription", @"read");
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
    BOOL asks = unanswered(@"share", share).count || unanswered(@"read", read).count;
    completion(asks ? HKAuthorizationRequestStatusShouldRequest : HKAuthorizationRequestStatusUnnecessary, nil);
  });
}
- (void)requestAuthorizationToShareTypes:(NSSet<HKSampleType *> *)share readTypes:(NSSet<HKObjectType *> *)read
                              completion:(void (^)(BOOL, NSError *))completion {
  check(share, @"NSHealthUpdateUsageDescription", @"share");
  check(read, @"NSHealthShareUsageDescription", @"read");
  // YES says that there was no error, not that anything was allowed.
  void (^done)(void) = ^{
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ completion(YES, nil); });
  };
  static NSMutableArray<void (^)(void)> *waiting;  // one sheet at a time
  UIViewController *presenter = self.authorizationViewControllerPresenter;
  void (^ask)(void) = ^{
    NSArray *toShare = unanswered(@"share", share), *toRead = unanswered(@"read", read);
    void (^end)(void) = ^{
      done();
      [waiting removeObjectAtIndex:0];
      if (waiting.count) waiting[0]();
    };
    if (!toShare.count && !toRead.count) return end();
    ApxHealthSheet *sheet = [[ApxHealthSheet alloc] initWithStyle:UITableViewStyleInsetGrouped];
    sheet.share = toShare;
    sheet.read = toRead;
    sheet.done = ^(NSDictionary *answers) {
      ApxPermissionSetAll(answers);
      end();
    };
    UIViewController *from = presenter;
    for (UIWindow *w in UIApplication.sharedApplication.windows)
      if (!from && w.isKeyWindow) from = w.rootViewController;
    if (!from) from = UIApplication.sharedApplication.windows.firstObject.rootViewController;
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    if (!from) {
      apx_log("HealthKit: no window to ask in: access stays undetermined");
      return end();
    }
    [from presentViewController:[[UINavigationController alloc] initWithRootViewController:sheet] animated:YES completion:nil];
  };
  ApxOnMain(^{
    if (!waiting) waiting = [NSMutableArray array];
    [waiting addObject:ask];
    if (waiting.count == 1) ask();
  });
}
@end
