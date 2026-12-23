#ifndef APX_UISTORYBOARDSEGUE_H
#define APX_UISTORYBOARDSEGUE_H
#import <UIKit/UIViewController.h>
@interface UIStoryboardSegue : NSObject
+ (instancetype)segueWithIdentifier:(NSString *)identifier source:(UIViewController *)source
                        destination:(UIViewController *)destination performHandler:(void (^)(void))performHandler;
- (instancetype)initWithIdentifier:(NSString *)identifier source:(UIViewController *)source
                       destination:(UIViewController *)destination;
@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, readonly) __kindof UIViewController *sourceViewController, *destinationViewController;
- (void)perform;
@end
// Which segue is being unwound.
@interface UIStoryboardUnwindSegueSource : NSObject
@property (nonatomic, readonly) UIViewController *sourceViewController;
@property (nonatomic, readonly) SEL unwindAction;
@property (nonatomic, readonly) id sender;
@end
@interface UIViewController (UIStoryboardUnwinding)
- (BOOL)canPerformUnwindSegueAction:(SEL)action fromViewController:(UIViewController *)from sender:(id)sender;
- (BOOL)canPerformUnwindSegueAction:(SEL)action fromViewController:(UIViewController *)from withSender:(id)sender;
- (NSArray<UIViewController *> *)allowedChildViewControllersForUnwindingFromSource:
    (UIStoryboardUnwindSegueSource *)source;
- (UIViewController *)childViewControllerContainingSegueSource:(UIStoryboardUnwindSegueSource *)source;
- (void)unwindForSegue:(UIStoryboardSegue *)segue towardsViewController:(UIViewController *)subsequent;
@end
#endif
