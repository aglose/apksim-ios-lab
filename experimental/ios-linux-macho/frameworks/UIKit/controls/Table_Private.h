// Table views and what their cells and headers know about them.
#import "Controls_Private.h"
#import "ListUpdates_Private.h"

// YES when Auto Layout decides the size of a view's content.
BOOL apx_has_constraints(UIView *view);
// The height of a cell's content view for a width, from its constraints or its configuration; 0 when neither says.
double apx_content_height(UIView *content, UIView *configured, double width);

@interface ApxSwipeActions : UIView
@property(nonatomic, readonly) double wanted;  // width of the buttons
@property(nonatomic, readonly) BOOL leading, fullSwipe;
// done runs when the action's handler calls its completion: the row closes.
- (instancetype)initWithConfiguration:(UISwipeActionsConfiguration *)c leading:(BOOL)leading done:(void (^)(void))done;
- (void)performFirst;
@end

@interface UITableView (ApxCells)
- (void)_apxSignTapped:(UITableViewCell *)cell;       // the minus or plus in front of a row being edited
- (void)_apxAccessoryTapped:(UITableViewCell *)cell;
- (void)_apxReorder:(UIGestureRecognizer *)g cell:(UITableViewCell *)cell;
@end

@interface UITableViewCell () {
 @package
  __weak UITableView *_table;
  NSIndexPath *_path;
  BOOL _grouped, _first, _last, _lines, _canMove, _wantsSelect, _ownInset, _ownBackground;
  double _margin, _shift;     // side margin; how far a swipe moved the content
  UIEdgeInsets _safe, _tableInset;
  UIColor *_lineColor;
  ApxSwipeActions *_actions;
  UITableViewCellEditingStyle _editStyle;
  int _corners;               // of an inset section: 1 top, 2 bottom
}
- (void)_apxTableChanged;     // after any of these changed
- (void)_apxConfigure;        // runs a pending configuration update
- (double)_apxLine;           // height of the separator, 0 without one
@end

@interface UITableViewHeaderFooterView () {
 @package
  BOOL _grouped, _footer, _titled;
  double _margin;
}
- (void)_apxSetTitle:(NSString *)title;
- (double)_apxHeightFor:(double)width;  // 0: its content does not say
@end
