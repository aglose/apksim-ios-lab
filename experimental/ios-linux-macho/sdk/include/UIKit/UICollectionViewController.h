#ifndef APX_UICOLLECTIONVIEWCONTROLLER_H
#define APX_UICOLLECTIONVIEWCONTROLLER_H
#import <UIKit/UIViewController.h>
#import <UIKit/UICollectionView.h>
@interface UICollectionViewController : UIViewController <UICollectionViewDelegate, UICollectionViewDataSource>
- (instancetype)initWithCollectionViewLayout:(UICollectionViewLayout *)layout;
- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil;
- (instancetype)initWithCoder:(NSCoder *)coder;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic) BOOL clearsSelectionOnViewWillAppear, installsStandardGestureForInteractiveMovement;
@property (nonatomic, readonly) UICollectionViewLayout *collectionViewLayout;
@end
#endif
