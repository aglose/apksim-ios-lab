#ifndef APX_UIPOPOVERCONTROLLER_H
#define APX_UIPOPOVERCONTROLLER_H
#import <UIKit/UIPopoverPresentationController.h>
#import <UIKit/UIStoryboardSegue.h>
@class UIPopoverController;
@protocol UIPopoverControllerDelegate <NSObject>
@optional
- (BOOL)popoverControllerShouldDismissPopover:(UIPopoverController *)popoverController;
- (void)popoverControllerDidDismissPopover:(UIPopoverController *)popoverController;
- (void)popoverController:(UIPopoverController *)popoverController willRepositionPopoverToRect:(inout CGRect *)rect
                   inView:(inout UIView **)view;
@end
// Only for the iPad: apps ask for the idiom before they make one.
@interface UIPopoverController : NSObject <UIAppearanceContainer>
- (instancetype)initWithContentViewController:(UIViewController *)viewController;
@property (nonatomic, weak) id<UIPopoverControllerDelegate> delegate;
@property (nonatomic, strong) UIViewController *contentViewController;
- (void)setContentViewController:(UIViewController *)viewController animated:(BOOL)animated;
@property (nonatomic) CGSize popoverContentSize;
- (void)setPopoverContentSize:(CGSize)size animated:(BOOL)animated;
@property (nonatomic, readonly, getter=isPopoverVisible) BOOL popoverVisible;
@property (nonatomic, readonly) UIPopoverArrowDirection popoverArrowDirection;
@property (nonatomic, copy) NSArray<__kindof UIView *> *passthroughViews;
- (void)presentPopoverFromRect:(CGRect)rect inView:(UIView *)view
      permittedArrowDirections:(UIPopoverArrowDirection)arrowDirections animated:(BOOL)animated;
- (void)presentPopoverFromBarButtonItem:(UIBarButtonItem *)item
               permittedArrowDirections:(UIPopoverArrowDirection)arrowDirections animated:(BOOL)animated;
- (void)dismissPopoverAnimated:(BOOL)animated;
@property (nonatomic, copy) UIColor *backgroundColor;
@property (nonatomic) UIEdgeInsets popoverLayoutMargins;
@property (nonatomic, strong) Class popoverBackgroundViewClass;
@end
@interface UIStoryboardPopoverSegue : UIStoryboardSegue
@property (nonatomic, strong, readonly) UIPopoverController *popoverController;
@end
#endif
