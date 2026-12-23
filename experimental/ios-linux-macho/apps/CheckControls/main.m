// Controls and tables. The checks that need no finger run at launch, in a window; check.py taps the rest.
#import "check.h"
#include <stdlib.h>
int failures, checks;
UIViewController *demo(void);

NSString *raised(void (^block)(void)) {
  @try {
    block();
  } @catch (NSException *e) {
    return e.name;
  }
  return nil;
}

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  self.window.rootViewController = [[UIViewController alloc] init];
  [self.window makeKeyAndVisible];
  tables(self.window);
  controls(self.window);
  // The rest waits for turns of the run loop, which need the app to have started: check.py says when.
  UIButton *start = [UIButton buttonWithType:UIButtonTypeSystem];
  [start setTitle:@"Check controllers" forState:UIControlStateNormal];
  start.frame = CGRectMake(20, 300, 300, 50);
  [start addTarget:self action:@selector(rest) forControlEvents:UIControlEventTouchUpInside];
  [self.window.rootViewController.view addSubview:start];
  return YES;
}
- (void)rest {
  BOOL pad = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
  if (!pad) controllers(self.window);
  private_names(self.window);
  split(self.window);
  self.window.rootViewController = pad ? splitDemo() : demo();
  printf("%s CheckControls: %d checks, %d failed\n", failures ? "FAIL" : "PASS", checks, failures);
  fflush(stdout);
}
@end

int main(int argc, char **argv) {
  @autoreleasepool {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
  }
}
