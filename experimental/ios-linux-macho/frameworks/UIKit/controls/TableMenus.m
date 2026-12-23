// The context menus of rows: the table is the delegate of an interaction of its own, as on iOS.
#import "Table_Private.h"

@implementation UITableView (ApxMenus)
- (void)_apxSetUpMenus {
  UIContextMenuInteraction *mine = nil;
  for (id<UIInteraction> i in self.interactions)
    if ([i isKindOfClass:[UIContextMenuInteraction class]] && ((UIContextMenuInteraction *)i).delegate == (id)self)
      mine = i;
  BOOL wanted =
      [self.delegate respondsToSelector:@selector(tableView:contextMenuConfigurationForRowAtIndexPath:point:)];
  if (wanted && !mine) [self addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:(id)self]];
  else if (!wanted && mine) [self removeInteraction:mine];
}
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)p {
  NSIndexPath *path = self.editing ? nil : [self indexPathForRowAtPoint:p];
  id<UITableViewDelegate> d = self.delegate;
  if (!path || ![d respondsToSelector:@selector(tableView:contextMenuConfigurationForRowAtIndexPath:point:)])
    return nil;
  return [d tableView:self contextMenuConfigurationForRowAtIndexPath:path point:p];
}
- (CGRect)_apxMenuPlace:(CGPoint)p {
  NSIndexPath *path = [self indexPathForRowAtPoint:p];
  return path ? [self rectForRowAtIndexPath:path] : [super _apxMenuPlace:p];
}
@end
