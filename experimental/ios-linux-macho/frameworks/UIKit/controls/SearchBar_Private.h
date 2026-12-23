#import "Controls_Private.h"
@protocol ApxSearchBarOwner <NSObject>
- (void)_apxSearchBarBegan:(UISearchBar *)bar;
- (void)_apxSearchBarChanged:(UISearchBar *)bar;  // text or scope
- (void)_apxSearchBarCancelled:(UISearchBar *)bar;
@end
@interface UISearchBar (ApxOwner)
@property(nonatomic, weak) id<ApxSearchBarOwner> _apxOwner;  // its search controller; the delegate is the app's
@end
