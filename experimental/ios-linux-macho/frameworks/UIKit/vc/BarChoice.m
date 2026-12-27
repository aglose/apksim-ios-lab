// "Customize Toolbar" in the overflow menu of a navigation bar on an iPad: a list of the groups in the middle of the bar that the
// user may move, and one of those that can be put in. The bar shows each change at once, and it is kept with it.
// UNDOCUMENTED: how it looks; the words; that a fixed group is not in the list.
#import "VC_Private.h"
#import "../controls/Bars_Private.h"

@interface ApxBarChoice : UITableViewController
@end
@implementation ApxBarChoice {
  __weak UINavigationItem *_item;
  NSMutableArray<UIBarButtonItemGroup *> *_in, *_out;
  NSMutableArray<NSString *> *_hiddenIn, *_hiddenOut;  // groups that the app does not show now stay where they were
}
- (instancetype)initWithItem:(UINavigationItem *)item {
  if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
    _item = item;
    self.title = apx_kit_string(@"Customize Toolbar");
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:apx_kit_string(@"Reset") style:UIBarButtonItemStylePlain target:self
                                                                            action:@selector(_apxReset)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self
                                                                                           action:@selector(_apxEnd)];
    [self _apxRead];
  }
  return self;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  self.tableView.editing = YES;
}
- (void)_apxRead {
  _in = [NSMutableArray array], _out = [NSMutableArray array], _hiddenIn = [NSMutableArray array], _hiddenOut = [NSMutableArray array];
  for (UIBarButtonItemGroup *g in [_item _apxArranged])
    if (g->_identifier && g.hidden) [g->_isLeftOut ? _hiddenOut : _hiddenIn addObject:g->_identifier];
    else if (g->_identifier) [g->_isLeftOut ? _out : _in addObject:g];
}
- (void)_apxReset {
  [_item _apxKeep:nil out:nil];
  [self _apxRead];
  [self.tableView reloadData];
}
- (void)_apxEnd { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)_apxKeep {
  [_item _apxKeep:[[_in valueForKey:@"_apxIdentifier"] arrayByAddingObjectsFromArray:_hiddenIn]
              out:[[_out valueForKey:@"_apxIdentifier"] arrayByAddingObjectsFromArray:_hiddenOut]];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section { return section ? _out.count : _in.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
  UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"group"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"group"];
  UIBarButtonItemGroup *g = (path.section ? _out : _in)[path.row];
  NSMutableArray *names = [NSMutableArray array];
  for (UIBarButtonItem *i in g->_representativeItem ? @[ g->_representativeItem ] : g.barButtonItems)
    if (i._apxElement.title.length) [names addObject:i._apxElement.title];
  c.textLabel.text = names.count ? [names componentsJoinedByString:@", "] : g->_identifier;
  UIBarButtonItem *first = g->_representativeItem ?: g.barButtonItems.firstObject;
  c.imageView.image = first ? first._apxElement.image : nil;
  return c;
}
- (UITableViewCellEditingStyle)tableView:(UITableView *)t editingStyleForRowAtIndexPath:(NSIndexPath *)path {
  if (path.section) return UITableViewCellEditingStyleInsert;
  return _in[path.row]->_isOptional ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
  [self _apxMove:path to:path.section ? [NSIndexPath indexPathForRow:_in.count inSection:0] : [NSIndexPath indexPathForRow:0 inSection:1]];
  [t reloadData];
}
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)path { return YES; }
- (NSIndexPath *)tableView:(UITableView *)t targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from toProposedIndexPath:(NSIndexPath *)to {
  if (from.section || !to.section || _in[from.row]->_isOptional) return to;
  return [NSIndexPath indexPathForRow:_in.count - 1 inSection:0];  // it cannot be taken out
}
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
  [self _apxMove:from to:to];
  // What a row can do depends on the list that it is in, and it is still on its way.
  if (from.section != to.section) dispatch_async(dispatch_get_main_queue(), ^{ [self.tableView reloadData]; });
}
- (void)_apxMove:(NSIndexPath *)from to:(NSIndexPath *)to {
  NSMutableArray *a = from.section ? _out : _in, *b = to.section ? _out : _in;
  UIBarButtonItemGroup *g = a[from.row];
  [a removeObjectAtIndex:from.row];
  [b insertObject:g atIndex:MIN(to.row, b.count)];
  [self _apxKeep];
}
@end

void apx_choose_bar_groups(UINavigationItem *item, UIView *bar) {
  UIViewController *over = bar.window.rootViewController;
  while (over.presentedViewController && !over.presentedViewController.beingDismissed) over = over.presentedViewController;
  if (!over) return;
  UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[[ApxBarChoice alloc] initWithItem:item]];
  nav.modalPresentationStyle = UIModalPresentationPopover;
  nav.preferredContentSize = CGSizeMake(360, 480);
  nav.popoverPresentationController.sourceItem = item.overflowPresentationSource;
  [over presentViewController:nav animated:YES completion:nil];
}
