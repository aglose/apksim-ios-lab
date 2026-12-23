#ifndef APX_UIPRESENTATIONCONTROLLER_H
#define APX_UIPRESENTATIONCONTROLLER_H
#import <UIKit/UIViewController.h>
#import <UIKit/UIViewControllerTransitioning.h>
#import <UIKit/UIBarItem.h>
@class UIPresentationController, UISheetPresentationController;
@protocol UIAdaptivePresentationControllerDelegate <NSObject>
@optional
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller;
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller
                                                               traitCollection:(UITraitCollection *)traitCollection;
- (UIViewController *)presentationController:(UIPresentationController *)controller
    viewControllerForAdaptivePresentationStyle:(UIModalPresentationStyle)style;
- (BOOL)presentationControllerShouldDismiss:(UIPresentationController *)presentationController;
- (void)presentationControllerWillDismiss:(UIPresentationController *)presentationController;
- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController;
- (void)presentationControllerDidAttemptToDismiss:(UIPresentationController *)presentationController;
@end
@interface UIPresentationController : NSObject <UIContentContainer>
@property (nonatomic, strong, readonly) UIViewController *presentingViewController, *presentedViewController;
@property (nonatomic, readonly) UIModalPresentationStyle presentationStyle, adaptivePresentationStyle;
@property (nonatomic, readonly, strong) UIView *containerView;
@property (nonatomic, weak) id<UIAdaptivePresentationControllerDelegate> delegate;
- (instancetype)initWithPresentedViewController:(UIViewController *)presentedViewController
                       presentingViewController:(UIViewController *)presentingViewController;
- (void)containerViewWillLayoutSubviews;
- (void)containerViewDidLayoutSubviews;
@property (nonatomic, readonly) UIView *presentedView;
@property (nonatomic, readonly) CGRect frameOfPresentedViewInContainerView;
@property (nonatomic, readonly) BOOL shouldPresentInFullscreen, shouldRemovePresentersView;
- (void)presentationTransitionWillBegin;
- (void)presentationTransitionDidEnd:(BOOL)completed;
- (void)dismissalTransitionWillBegin;
- (void)dismissalTransitionDidEnd:(BOOL)completed;
@end
typedef NS_OPTIONS(NSUInteger, UIPopoverArrowDirection) {
  UIPopoverArrowDirectionUp = 1 << 0, UIPopoverArrowDirectionDown = 1 << 1, UIPopoverArrowDirectionLeft = 1 << 2,
  UIPopoverArrowDirectionRight = 1 << 3, UIPopoverArrowDirectionAny = 15, UIPopoverArrowDirectionUnknown = NSUIntegerMax,
};
@protocol UIPopoverPresentationControllerDelegate <UIAdaptivePresentationControllerDelegate>
@optional
- (void)prepareForPopoverPresentation:(UIPopoverPresentationController *)popoverPresentationController;
@end
@interface UIPopoverPresentationController : UIPresentationController
@property (nonatomic, weak) id<UIPopoverPresentationControllerDelegate> delegate;
@property (nonatomic) UIPopoverArrowDirection permittedArrowDirections;
@property (nonatomic, strong) UIView *sourceView;
@property (nonatomic) CGRect sourceRect;
@property (nonatomic) BOOL canOverlapSourceViewRect;
@property (nonatomic, strong) UIBarButtonItem *barButtonItem;
@property (nonatomic, readonly) UIPopoverArrowDirection arrowDirection;
@property (nonatomic, copy) NSArray<UIView *> *passthroughViews;
@property (nonatomic, copy) UIColor *backgroundColor;
@property (nonatomic) UIEdgeInsets popoverLayoutMargins;
@end
typedef NSString *UISheetPresentationControllerDetentIdentifier NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UISheetPresentationControllerDetentIdentifier const UISheetPresentationControllerDetentIdentifierMedium,
    UISheetPresentationControllerDetentIdentifierLarge;
UIKIT_EXTERN const CGFloat UISheetPresentationControllerAutomaticDimension;
@protocol UISheetPresentationControllerDetentResolutionContext <NSObject>
@property (nonatomic, readonly) UITraitCollection *containerTraitCollection;
@property (nonatomic, readonly) CGFloat maximumDetentValue;
@end
@interface UISheetPresentationControllerDetent : NSObject
+ (instancetype)mediumDetent;
+ (instancetype)largeDetent;
+ (instancetype)customDetentWithIdentifier:(UISheetPresentationControllerDetentIdentifier)identifier
    resolver:(CGFloat (^)(id<UISheetPresentationControllerDetentResolutionContext> context))resolver;
@property (nonatomic, readonly) UISheetPresentationControllerDetentIdentifier identifier;
@end
@protocol UISheetPresentationControllerDelegate <UIAdaptivePresentationControllerDelegate>
@optional
- (void)sheetPresentationControllerDidChangeSelectedDetentIdentifier:(UISheetPresentationController *)sheet;
@end
@interface UISheetPresentationController : UIPresentationController
@property (nonatomic, weak) id<UISheetPresentationControllerDelegate> delegate;
@property (nonatomic, strong) UIView *sourceView;
@property (nonatomic) BOOL prefersEdgeAttachedInCompactHeight, widthFollowsPreferredContentSizeWhenEdgeAttached,
    prefersGrabberVisible, prefersScrollingExpandsWhenScrolledToEdge, prefersPageSizing;
@property (nonatomic) CGFloat preferredCornerRadius;
@property (nonatomic, copy) NSArray<UISheetPresentationControllerDetent *> *detents;
@property (nonatomic, copy) UISheetPresentationControllerDetentIdentifier selectedDetentIdentifier,
    largestUndimmedDetentIdentifier;
- (void)animateChanges:(void(NS_NOESCAPE ^)(void))changes;
- (void)invalidateDetents;
@end
#endif
