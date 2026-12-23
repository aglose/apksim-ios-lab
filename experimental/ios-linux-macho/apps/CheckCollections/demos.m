// What fingers do: check.py drives these and reads the log.
#import "Check.h"

@interface GridDemo : UICollectionViewController
@end
@implementation GridDemo {
  Source *_source;
}
- (void)viewDidLoad {
  [super viewDidLoad];
  _source = [Source counts:@[ @60 ]];
  _source.log = nil;
  _source.movable = YES;
  UICollectionView *v = self.collectionView;
  [v registerClass:[Cell class] forCellWithReuseIdentifier:@"cell"];
  v.accessibilityIdentifier = @"grid";
  __weak UICollectionView *weak = v;
  _source.dress = ^(UICollectionViewCell *c, NSIndexPath *p) {
    if (!c.selectedBackgroundView) {
      c.selectedBackgroundView = [[UIView alloc] init];
      c.selectedBackgroundView.backgroundColor = UIColor.systemOrangeColor;
      c.contentView.layer.borderWidth = 1;
    }
    (void)weak;
  };
  v.dataSource = self;
  v.delegate = self;
}
#define SAY(...) printf("%s\n", F(__VA_ARGS__).UTF8String), fflush(stdout)
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)s { return _source.sections[s].count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)p {
  return [_source collectionView:v cellForItemAtIndexPath:p];
}
- (BOOL)collectionView:(UICollectionView *)v shouldHighlightItemAtIndexPath:(NSIndexPath *)p {
  SAY(@"may light %@", path(p));
  return YES;
}
- (void)collectionView:(UICollectionView *)v didHighlightItemAtIndexPath:(NSIndexPath *)p { SAY(@"lit %@", path(p)); }
- (void)collectionView:(UICollectionView *)v didUnhighlightItemAtIndexPath:(NSIndexPath *)p { SAY(@"unlit %@", path(p)); }
- (BOOL)collectionView:(UICollectionView *)v shouldSelectItemAtIndexPath:(NSIndexPath *)p {
  SAY(@"may select %@", path(p));
  return p.item != 2;
}
- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)p { SAY(@"selected %@", path(p)); }
- (void)collectionView:(UICollectionView *)v didDeselectItemAtIndexPath:(NSIndexPath *)p { SAY(@"deselected %@", path(p)); }
- (void)collectionView:(UICollectionView *)v moveItemAtIndexPath:(NSIndexPath *)a toIndexPath:(NSIndexPath *)b {
  [_source collectionView:v moveItemAtIndexPath:a toIndexPath:b];
  SAY(@"moved %@ to %@", path(a), path(b));
}
@end

@implementation Demos
- (void)viewDidLoad {
  [super viewDidLoad];
  UICollectionViewFlowLayout *f = [[UICollectionViewFlowLayout alloc] init];
  f.itemSize = CGSizeMake(90, 60);
  f.sectionInset = UIEdgeInsetsMake(10, 10, 10, 10);
  GridDemo *g = [[GridDemo alloc] initWithCollectionViewLayout:f];
  g.title = @"Grid";
  self.viewControllers = @[ g ];
}
@end
