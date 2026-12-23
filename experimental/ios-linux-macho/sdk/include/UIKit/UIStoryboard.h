#ifndef APX_UISTORYBOARD_H
#define APX_UISTORYBOARD_H
#import <UIKit/UIViewController.h>
#import <UIKit/UIStoryboardSegue.h>
typedef __kindof UIViewController * (^UIStoryboardViewControllerCreator)(NSCoder *coder);
@interface UIStoryboard : NSObject
+ (UIStoryboard *)storyboardWithName:(NSString *)name bundle:(NSBundle *)storyboardBundleOrNil;
- (__kindof UIViewController *)instantiateInitialViewController;
- (__kindof UIViewController *)instantiateInitialViewControllerWithCreator:(UIStoryboardViewControllerCreator)block;
- (__kindof UIViewController *)instantiateViewControllerWithIdentifier:(NSString *)identifier;
- (__kindof UIViewController *)instantiateViewControllerWithIdentifier:(NSString *)identifier
                                                               creator:(UIStoryboardViewControllerCreator)block;
@end
#endif
