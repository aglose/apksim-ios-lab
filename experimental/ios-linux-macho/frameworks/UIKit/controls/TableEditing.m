// Editing of table views.
#import "Table_Private.h"

@implementation UITableView (ApxEditing)
- (void)_apxSetUpEditing {
}
- (void)_apxCloseSwipe {
}
- (void)_apxDressEditing:(UITableViewCell *)c at:(NSIndexPath *)path {
  id<UITableViewDataSource> source = self.dataSource;
  id<UITableViewDelegate> d = self.delegate;
  if (!self.editing) {
    if (c.editing) [c setEditing:NO animated:NO];
    return;
  }
  BOOL can = ![source respondsToSelector:@selector(tableView:canEditRowAtIndexPath:)] ||
             [source tableView:self canEditRowAtIndexPath:path];
  UITableViewCellEditingStyle style = UITableViewCellEditingStyleNone;
  if (can) style = [d respondsToSelector:@selector(tableView:editingStyleForRowAtIndexPath:)]
                       ? [d tableView:self editingStyleForRowAtIndexPath:path] : UITableViewCellEditingStyleDelete;
  c->_editStyle = style;
  c->_wantsSelect = self.allowsMultipleSelectionDuringEditing;
  c->_canMove = [source respondsToSelector:@selector(tableView:moveRowAtIndexPath:toIndexPath:)] &&
                (![source respondsToSelector:@selector(tableView:canMoveRowAtIndexPath:)] ||
                 [source tableView:self canMoveRowAtIndexPath:path]);
  c.showsReorderControl = c->_canMove;
  if ([d respondsToSelector:@selector(tableView:shouldIndentWhileEditingRowAtIndexPath:)])
    c.shouldIndentWhileEditing = [d tableView:self shouldIndentWhileEditingRowAtIndexPath:path];
  if (can || c->_canMove) [c setEditing:YES animated:NO];
}
- (void)_apxLayoutIndex {
}
- (void)_apxReloadIndex {
}
@end
@implementation UITableView (ApxCells)
- (void)_apxSignTapped:(UITableViewCell *)cell {
}
- (void)_apxAccessoryTapped:(UITableViewCell *)cell {
  id<UITableViewDelegate> d = self.delegate;
  if (cell->_path) apx_cell_segue(cell, YES);
  if (cell->_path && [d respondsToSelector:@selector(tableView:accessoryButtonTappedForRowWithIndexPath:)])
    [d tableView:self accessoryButtonTappedForRowWithIndexPath:cell->_path];
}
- (void)_apxReorder:(UIGestureRecognizer *)g cell:(UITableViewCell *)cell {
}
@end
