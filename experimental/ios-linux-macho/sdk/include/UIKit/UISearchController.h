#ifndef APX_UISEARCHCONTROLLER_H
#define APX_UISEARCHCONTROLLER_H
#import <UIKit/UIViewController.h>
#import <UIKit/UISearchBar.h>
@class UISearchController;
@protocol UISearchControllerDelegate <NSObject>
@optional
- (void)willPresentSearchController:(UISearchController *)searchController;
- (void)didPresentSearchController:(UISearchController *)searchController;
- (void)willDismissSearchController:(UISearchController *)searchController;
- (void)didDismissSearchController:(UISearchController *)searchController;
- (void)presentSearchController:(UISearchController *)searchController;
@end
@protocol UISearchResultsUpdating <NSObject>
@required
- (void)updateSearchResultsForSearchController:(UISearchController *)searchController;
@end
@interface UISearchController : UIViewController
- (instancetype)initWithSearchResultsController:(UIViewController *)searchResultsController;
@property (nonatomic, weak) id<UISearchResultsUpdating> searchResultsUpdater;
@property (nonatomic, getter=isActive) BOOL active;
@property (nonatomic, weak) id<UISearchControllerDelegate> delegate;
@property (nonatomic) BOOL dimsBackgroundDuringPresentation, obscuresBackgroundDuringPresentation;
@property (nonatomic) BOOL hidesNavigationBarDuringPresentation;
@property (nonatomic, readonly) UIViewController *searchResultsController;
@property (nonatomic, readonly) UISearchBar *searchBar;
@property (nonatomic) BOOL automaticallyShowsSearchResultsController, showsSearchResultsController, automaticallyShowsCancelButton,
    automaticallyShowsScopeBar;
@end
#endif
