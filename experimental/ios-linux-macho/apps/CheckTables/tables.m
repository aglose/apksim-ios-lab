// Tables and lists in text, the document menu, the main menu's keys, a cell's menu, and what a configuration shares.
#import "more.h"
#import <Contacts/Contacts.h>

@interface TablePage : Page
@end
@implementation TablePage
static NSTextTableBlock *cell(NSTextTable *t, NSInteger row, NSInteger rows, NSInteger column, NSInteger columns, UIColor *color) {
  NSTextTableBlock *b = [[NSTextTableBlock alloc] initWithTable:t startingRow:row rowSpan:rows startingColumn:column columnSpan:columns];
  b.backgroundColor = color;
  [b setWidth:4 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerPadding];
  [b setWidth:2 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerBorder];
  [b setBorderColor:UIColor.blackColor];
  return b;
}
static NSAttributedString *in(NSString *text, NSTextBlock *block, NSTextList *list) {
  NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
  if (block) p.textBlocks = @[ block ];
  if (list) p.textLists = @[ list ];
  return [[NSAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName : [UIFont systemFontOfSize:16], NSParagraphStyleAttributeName : p}];
}
static NSAttributedString *table(void) {
  NSTextTable *t = [NSTextTable new];
  t.numberOfColumns = 3;
  t.hidesEmptyCells = YES;
  NSMutableAttributedString *s = [NSMutableAttributedString new];
  [s appendAttributedString:in(@"before\n", nil, nil)];
  NSTextTableBlock *red = cell(t, 0, 1, 0, 1, UIColor.redColor);
  [red setContentWidth:38 type:NSTextBlockValueTypeAbsolute];  // with its edges 50
  [s appendAttributedString:in(@"a\n", red, nil)];
  [s appendAttributedString:in(@"wide text that needs more than one line\nand two paragraphs\n", cell(t, 0, 1, 1, 2, UIColor.greenColor), nil)];
  NSTextTableBlock *tall = cell(t, 1, 2, 0, 1, UIColor.blueColor);
  tall.verticalAlignment = NSTextBlockVerticalAlignmentBottom;
  [s appendAttributedString:in(@"t\n", tall, nil)];
  [s appendAttributedString:in(@"b\n", cell(t, 1, 1, 1, 1, UIColor.yellowColor), nil)];
  [s appendAttributedString:in(@"\n", cell(t, 1, 1, 2, 1, UIColor.yellowColor), nil)];
  [s appendAttributedString:in(@"c\n", cell(t, 2, 1, 1, 2, UIColor.cyanColor), nil)];
  [s appendAttributedString:in(@"after", nil, nil)];
  return s;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  UITextView *v = [[UITextView alloc] initWithFrame:CGRectMake(0, 60, 260, 330)];
  v.textContainerInset = UIEdgeInsetsZero;
  v.textContainer.lineFragmentPadding = 0;
  v.scrollEnabled = NO;
  v.attributedText = table();
  [self.view addSubview:v];
  NSString *text = v.text;
  CGRect (^at)(NSString *) = ^(NSString *what) {
    return [v caretRectForPosition:[v positionFromPosition:v.beginningOfDocument offset:(NSInteger)[text rangeOfString:what].location]];
  };
  CGRect a = at(@"a\n"), wide = at(@"wide"), two = at(@"and two"), t = at(@"t\nb"), b = at(@"b\n\n"), c = at(@"c\n"), after = at(@"after");
  CHECK(fabs(CGRectGetMidX(a) - 6) < 2 && fabs(CGRectGetMidX(wide) - 56) < 2, "columns: %g %g", CGRectGetMidX(a), CGRectGetMidX(wide));
  CHECK(fabs(a.origin.y - wide.origin.y) < 1, "cells of a row stand side by side");
  CHECK(two.origin.y > wide.origin.y + 1.9 * wide.size.height && fabs(CGRectGetMidX(two) - 56) < 2, "a cell has lines and paragraphs: %g", two.origin.y - wide.origin.y);
  CHECK(b.origin.y > two.origin.y && c.origin.y > b.origin.y && fabs(t.origin.y - c.origin.y) < 1, "over two rows, at the bottom: %g %g %g", t.origin.y, b.origin.y, c.origin.y);
  CHECK(after.origin.y > c.origin.y + c.size.height && CGRectGetMidX(after) < 2, "the text goes on after it");
  UITextPosition *hit = [v closestPositionToPoint:CGPointMake(200, wide.origin.y + 8)];
  CHECK([v offsetFromPosition:v.beginningOfDocument toPosition:hit] > (NSInteger)[text rangeOfString:@"wide"].location, "a point in a cell");
  NSData *kept = [NSKeyedArchiver archivedDataWithRootObject:cell([NSTextTable new], 3, 1, 2, 4, UIColor.redColor) requiringSecureCoding:YES error:NULL];
  NSTextTableBlock *back = [NSKeyedUnarchiver unarchivedObjectOfClass:NSTextTableBlock.class fromData:kept error:NULL];
  CHECK(back.startingRow == 3 && back.columnSpan == 4 && [back widthForLayer:NSTextBlockLayerBorder rectEdge:CGRectMaxYEdge] == 2, "a cell in an archive");
  // Tables with numbers that nobody means end as plain text.
  NSTextTable *huge = [NSTextTable new];
  huge.numberOfColumns = NSIntegerMax;
  CGSize s = [in(@"x\ny", cell(huge, NSIntegerMax, NSIntegerMax, NSIntegerMax, NSIntegerMax, nil), nil) boundingRectWithSize:CGSizeMake(100, 1000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size;
  CHECK(s.height > 20 && s.height < 60, "a table without end: %g", s.height);
  NSTextTableBlock *odd = cell([NSTextTable new], NSIntegerMax, NSIntegerMax, 0, 1, nil);
  [odd setWidth:-1e300 type:NSTextBlockValueTypeAbsolute forLayer:NSTextBlockLayerMargin];
  [odd setValue:1e300 type:NSTextBlockValueTypePercentage forDimension:NSTextBlockDimensionWidth];
  s = [in(@"x\ny", odd, nil) boundingRectWithSize:CGSizeMake(100, 1000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size;
  CHECK(isfinite(s.width) && isfinite(s.height), "a cell with odd widths: %g %g", s.width, s.height);
  CHECK([CNContactFormatter stringFromContact:(CNContact *_Nonnull)nil style:CNContactFormatterStyleFullName] == nil, "no contact has no name");

  NSTextList *roman = [[NSTextList alloc] initWithMarkerFormat:[NSTextListMarkerDecimal stringByAppendingString:@"."] options:0 startingItemNumber:8];
  UITextView *l = [[UITextView alloc] initWithFrame:CGRectMake(0, 420, 260, 120)];
  l.textContainerInset = UIEdgeInsetsZero;
  l.textContainer.lineFragmentPadding = 0;
  l.attributedText = in(@"one\ntwo that goes on for more than one line of it\nthree", nil, roman);
  [self.view addSubview:l];
  CGRect first = [l caretRectForPosition:l.beginningOfDocument];
  CHECK(fabs(CGRectGetMidX(first) - 36) < 2, "an item begins after its marker: %g", CGRectGetMidX(first));
  CGRect down = [l caretRectForPosition:[l positionFromPosition:l.beginningOfDocument offset:40]];
  CHECK(down.origin.y > first.origin.y + 30 && down.origin.x > 35, "and so do its other lines");
}
@end

@interface MenuPage : Page <UIDocumentMenuDelegate, UICollectionViewDataSource>
@end
@implementation MenuPage
- (UICollectionView *)list {
  UICollectionLayoutListConfiguration *c = [[UICollectionLayoutListConfiguration alloc] initWithAppearance:UICollectionLayoutListAppearancePlain];
  UICollectionView *v = [[UICollectionView alloc] initWithFrame:CGRectMake(0, 200, 390, 60) collectionViewLayout:[UICollectionViewCompositionalLayout layoutWithListConfiguration:c]];
  [v registerClass:UICollectionViewListCell.class forCellWithReuseIdentifier:@"c"];
  v.dataSource = self;
  return v;
}
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)s { return 1; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)p {
  UICollectionViewListCell *c = [v dequeueReusableCellWithReuseIdentifier:@"c" forIndexPath:p];
  UIListContentConfiguration *t = c.defaultContentConfiguration;
  t.text = @"Size";
  c.contentConfiguration = t;
  UIMenu *menu = [UIMenu menuWithTitle:@"" children:@[ [UIAction actionWithTitle:@"Small" image:nil identifier:nil handler:^(UIAction *a) {}], [UIAction actionWithTitle:@"Large" image:nil identifier:nil handler:^(UIAction *a) {}] ]];
  UICellAccessoryPopUpMenu *a = [[UICellAccessoryPopUpMenu alloc] initWithMenu:menu];
  a.selectedElementDidChangeHandler = ^(UIMenu *m) { say(@"size %@", m.selectedElements.firstObject.title); };
  c.accessories = @[ a ];
  return c;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  [self.view addSubview:self.list];
  [self button:@"documents" at:CGRectMake(20, 300, 120, 40) does:^{
    UIDocumentMenuViewController *m = [[UIDocumentMenuViewController alloc] initWithDocumentTypes:@[ @"public.text" ] inMode:UIDocumentPickerModeImport];
    [m addOptionWithTitle:@"Take a photo" image:nil order:UIDocumentMenuOrderFirst handler:^{ say(@"own option"); }];
    m.delegate = self;
    [self presentViewController:m animated:YES completion:nil];
  }];
  UIActivityItemsConfiguration *c = [UIActivityItemsConfiguration activityItemsConfigurationWithObjects:@[ @"shared words" ]];
  c.metadataProvider = ^id(UIActivityItemsConfigurationMetadataKey key) { return key == UIActivityItemsConfigurationMetadataKeyTitle ? @"A title" : nil; };
  self.activityItemsConfiguration = c;
  CHECK([c activityItemsConfigurationSupportsInteraction:UIActivityItemsConfigurationInteractionShare] && c.itemProvidersForActivityItemsConfiguration.count == 1, "a configuration");
  [self button:@"share" at:CGRectMake(20, 360, 120, 40) does:^{
    UIActivityViewController *a = [[UIActivityViewController alloc] initWithActivityItemsConfiguration:self.activityItemsConfiguration];
    a.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *error) { say(@"shared %d %@", done, UIPasteboard.generalPasteboard.string); };
    [self presentViewController:a animated:YES completion:nil];
  }];
}
- (void)documentMenu:(UIDocumentMenuViewController *)menu didPickDocumentPicker:(UIDocumentPickerViewController *)picker { say(@"a picker %d %d", picker != nil, self.presentedViewController == nil); }
- (void)documentMenuWasCancelled:(UIDocumentMenuViewController *)menu { say(@"no documents"); }
@end
