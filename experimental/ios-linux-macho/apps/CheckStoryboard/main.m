#import "Trips.h"

// ---- Controls ----
@interface BadgeView : UIView
@property (nonatomic, copy) NSString *caption;
@property (nonatomic) BOOL caps;
@end
@implementation BadgeView {
  UILabel *_label;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [super initWithCoder:coder])) {
    _label = [[UILabel alloc] initWithFrame:self.bounds];
    _label.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_label];
  }
  return self;
}
- (void)awakeFromNib {
  [super awakeFromNib];
  _label.text = self.caps ? self.caption.uppercaseString : self.caption;  // runtime attributes are set by now
}
- (void)layoutSubviews {
  [super layoutSubviews];
  _label.frame = self.bounds;
}
@end

@interface ControlsViewController : UIViewController
@property (nonatomic, weak) IBOutlet UILabel *state;
@property (nonatomic, weak) IBOutlet BadgeView *badge;
@property (nonatomic, strong) IBOutletCollection(UILabel) NSArray<UILabel *> *stars;
@property (nonatomic, weak) IBOutlet NSLayoutConstraint *high;
@end
@implementation ControlsViewController
- (void)viewDidLoad {
  [super viewDidLoad];
  NSArray *tags = [self.stars valueForKey:@"tag"];
  self.state.text = [NSString stringWithFormat:@"stars %@, corner %g, high %g", [tags componentsJoinedByString:@" "],
                                               self.badge.layer.cornerRadius, self.high.constant];
}
- (IBAction)changed:(UIControl *)sender {
  if ([sender isKindOfClass:[UISwitch class]]) self.state.text = ((UISwitch *)sender).on ? @"switch on" : @"switch off";
  else if ([sender isKindOfClass:[UISlider class]]) self.state.text = [NSString stringWithFormat:@"slider %.0f", ((UISlider *)sender).value];
  else self.state.text = [NSString stringWithFormat:@"segment %ld", (long)((UISegmentedControl *)sender).selectedSegmentIndex];
}
- (IBAction)badgeTapped:(UITapGestureRecognizer *)tap { self.state.text = [NSString stringWithFormat:@"%lu taps", tap.numberOfTapsRequired]; }
@end

// ---- Settings: the rows are the storyboard's ----
@interface SettingsViewController : UITableViewController
@property (nonatomic, strong) IBOutlet UIView *banner;
@property (nonatomic, weak) IBOutlet UILabel *bannerLabel;
@end
@implementation SettingsViewController
- (void)viewDidLoad {
  [super viewDidLoad];
  NSArray *top = [[NSBundle mainBundle] loadNibNamed:@"Banner" owner:self options:nil];
  self.bannerLabel.text = [NSString stringWithFormat:@"%lu object, %@", top.count, top.firstObject == self.banner ? @"the banner" : @"?"];
  self.tableView.tableHeaderView = self.banner;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  [tableView deselectRowAtIndexPath:indexPath animated:YES];
  if (indexPath.section == 1) [self presentViewController:[[HelpViewController alloc] init] animated:YES completion:nil];
  else self.bannerLabel.text = [NSString stringWithFormat:@"row %ld", (long)indexPath.row];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
  UITabBarController *tabs = (UITabBarController *)self.window.rootViewController;  // made from the storyboard already
  if (![tabs isKindOfClass:[UITabBarController class]] || tabs.viewControllers.count != 3) NSLog(@"FAIL: no storyboard");
  return YES;
}
@end

int main(int argc, char *argv[]) {
  @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class])); }
}
