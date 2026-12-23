#ifndef APX_UISTORYBOARD_H
#define APX_UISTORYBOARD_H
#import <UIKit/UIViewController.h>
@interface UIStoryboard : NSObject
+ (UIStoryboard *)storyboardWithName:(NSString *)name bundle:(NSBundle *)storyboardBundleOrNil;
- (__kindof UIViewController *)instantiateInitialViewController;
- (__kindof UIViewController *)instantiateInitialViewControllerWithCreator:(UIViewController * (^)(NSCoder *coder))block;
- (__kindof UIViewController *)instantiateViewControllerWithIdentifier:(NSString *)identifier;
- (__kindof UIViewController *)instantiateViewControllerWithIdentifier:(NSString *)identifier
                                                               creator:(UIViewController * (^)(NSCoder *coder))block;
@end
@interface UIStoryboardSegue : NSObject
+ (instancetype)segueWithIdentifier:(NSString *)identifier source:(UIViewController *)source
                        destination:(UIViewController *)destination performHandler:(void (^)(void))performHandler;
- (instancetype)initWithIdentifier:(NSString *)identifier source:(UIViewController *)source
                       destination:(UIViewController *)destination;
@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, readonly) __kindof UIViewController *sourceViewController, *destinationViewController;
- (void)perform;
@end
#endif
