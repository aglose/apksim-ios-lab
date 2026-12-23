#ifndef APX_UISTATERESTORATION_H
#define APX_UISTATERESTORATION_H
#import <UIKit/UIApplication.h>
#import <UIKit/UIView.h>
#import <UIKit/UIViewController.h>
UIKIT_EXTERN NSString *const UIStateRestorationViewControllerStoryboardKey,
    *const UIApplicationStateRestorationBundleVersionKey, *const UIApplicationStateRestorationUserInterfaceIdiomKey,
    *const UIApplicationStateRestorationTimestampKey, *const UIApplicationStateRestorationSystemVersionKey;
@protocol UIObjectRestoration;
@protocol UIStateRestoring <NSObject>
@optional
@property(nonatomic, readonly) id<UIStateRestoring> restorationParent;
@property(nonatomic, readonly) Class<UIObjectRestoration> objectRestorationClass;
- (void)encodeRestorableStateWithCoder:(NSCoder *)coder;
- (void)decodeRestorableStateWithCoder:(NSCoder *)coder;
- (void)applicationFinishedRestoringState;
@end
@protocol UIObjectRestoration
+ (id<UIStateRestoring>)objectWithRestorationIdentifierPath:(NSArray<NSString *> *)identifierComponents
                                                      coder:(NSCoder *)coder;
@end
@protocol UIViewControllerRestoration
+ (UIViewController *)viewControllerWithRestorationIdentifierPath:(NSArray<NSString *> *)identifierComponents
                                                            coder:(NSCoder *)coder;
@end
@protocol UIDataSourceModelAssociation
- (NSString *)modelIdentifierForElementAtIndexPath:(NSIndexPath *)idx inView:(UIView *)view;
- (NSIndexPath *)indexPathForElementWithModelIdentifier:(NSString *)identifier inView:(UIView *)view;
@end
@interface UIViewController (UIStateRestoration) <UIStateRestoring>
@property(nonatomic, copy) NSString *restorationIdentifier;
@property(nonatomic, strong) Class<UIViewControllerRestoration> restorationClass;
- (void)encodeRestorableStateWithCoder:(NSCoder *)coder;
- (void)decodeRestorableStateWithCoder:(NSCoder *)coder;
- (void)applicationFinishedRestoringState;
@end
@interface UIApplication (UIStateRestoration)
- (void)extendStateRestoration;
- (void)completeStateRestoration;
- (void)ignoreSnapshotOnNextApplicationLaunch;
+ (void)registerObjectForStateRestoration:(id<UIStateRestoring>)object
                    restorationIdentifier:(NSString *)restorationIdentifier;
@end
#endif
