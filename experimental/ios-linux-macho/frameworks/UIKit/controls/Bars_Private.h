#import "Controls_Private.h"
@interface UIBarItem () {
 @public
  __weak UIView *_owner;  // the bar that shows it
}
- (void)_apxChanged;
@end
@interface UIBarButtonItem () {
 @public
  UIView *_view;
  UIBarButtonSystemItem _system;
  BOOL _isSystem, _isSpace, _isFlexible, _isBack;
  // What the app gave the bars' own back button through this item, or through the appearance of items.
  NSMutableDictionary<NSNumber *, UIImage *> *_fills, *_backFills;  // by state
  NSMutableDictionary<NSNumber *, NSMutableDictionary<NSNumber *, UIImage *> *> *_styleFills;  // the same for one style
  UIOffset _backShift, _titleShift;
  double _fillShift, _backFillShift;
}
- (void)_apxSetMenuQuietly:(UIMenu *)menu;  // without a new layout of the bar
// The view a bar shows for the item (its custom view, or a button made on demand), its attributes for the bar.
- (UIView *)_apxViewWithAppearance:(UIBarButtonItemAppearance *)appearance;
- (UIMenuElement *)_apxElement;
- (UIView *)view;  // what [item valueForKey:@"view"] finds, as on iOS
@end
@protocol ApxBar <NSObject>
- (void)_apxItemsChanged;
@end
@interface UINavigationItem () {
 @public
  __weak UINavigationBar *_bar;
}
- (UIView *)_apxLargeSubtitle;
- (id)_apxLargeSubtitleText;
- (BOOL)_apxHasLargeSubtitle;
- (void)_apxChanged;
- (BOOL)_apxHasTitleMenu;
- (BOOL)_apxCanRename;
// With the groups of the item; a bar that shows the center has nothing of that in the menu.
- (NSArray<UIBarButtonItem *> *)_apxLeading;
- (NSArray<UIBarButtonItem *> *)_apxCenter;
- (NSArray<UIBarButtonItem *> *)_apxTrailing:(BOOL)center;
@end
@interface UIBarButtonItemGroup () {
 @public
  __weak UINavigationItem *_bar;
  BOOL _isLeftOut;  // the user would have to put it there first
}
- (UIMenuElement *)_apxElement;
@end
// A bar's appearance over what the scroll view under it says about that edge.
UINavigationBarAppearance *apx_edge_look(UIBarAppearance *look, UIScrollEdgeEffect *edge);
@interface UINavigationBar (ApxInternal)
- (void)_apxCancelRenamingOf:(UINavigationItem *)item;
- (void)_apxSetEdge:(UIScrollEdgeEffect *)edge;  // of the scroll view under it
- (void)_apxSetBack:(void (^)(void))action;  // what the back button does; without it the bar pops its own item
- (void)_apxSetScrolled:(BOOL)scrolled large:(double)height;  // content is under it; height of the large title now
- (double)_apxLargeTitleHeight;  // when it is all there; 0 when the top item shows none
- (double)_apxRowHeight;        // title and buttons, with the prompt
@property(nonatomic) BOOL _apxInSheet;
@property(nonatomic) BOOL _apxSearching;  // a search has taken the place of the row and the large title
@end
@interface UIToolbar (ApxInternal)
- (void)_apxSetEdge:(UIScrollEdgeEffect *)edge;
@end
@interface UITabBar (ApxInternal)
- (void)_apxSetEdge:(UIScrollEdgeEffect *)edge;
- (void)_apxSetScrolledUnder:(BOOL)under;
- (UIView *)_apxViewOf:(UITabBarItem *)item;
@property(nonatomic) BOOL _apxIsSmall;
@end
// The background of a bar as its appearance describes it. It is the bar's first subview and has the name it has on iOS: apps
// look for it to fade it, to colour it, or to take the line below it away.
@interface _UIBarBackground : UIView
@property(nonatomic) BOOL hidesShadow;
- (void)showAppearance:(UIBarAppearance *)appearance hairlineAtBottom:(BOOL)bottom;
@end
// The title, the back button and the items are in a view of this name. Apps look for it to set its margins, which are how
// far from the edges the buttons are: since iOS 11 a negative space no longer moves them.
@interface _UINavigationBarContentView : UIView
@end
UIFont *apx_title_font(void);
void apx_set_edge(UIView *bar, UIScrollEdgeEffect *edge);
// Places bar button items from an edge inwards; returns the room left. The first item is the outermost.
double apx_place_items(UIView *bar, UIView *into, NSArray<UIBarButtonItem *> *items, UIBarButtonItemAppearance *plain,
                       UIBarButtonItemAppearance *done, double x, BOOL from_right, CGRect area);
CGRect apx_tabs_over(UIView *bar);  // vc/TopTabs.m
