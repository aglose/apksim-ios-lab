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
  self.window.rootViewController = demo();
  printf("%s CheckControls: %d checks, %d failed\n", failures ? "FAIL" : "PASS", checks, failures);
  fflush(stdout);
  return YES;
}
@end

int main(int argc, char **argv) {
  @autoreleasepool {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
  }
}
