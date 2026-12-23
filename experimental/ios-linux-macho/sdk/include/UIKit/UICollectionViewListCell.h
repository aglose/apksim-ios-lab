#ifndef APX_UICOLLECTIONVIEWLISTCELL_H
#define APX_UICOLLECTIONVIEWLISTCELL_H
#import <UIKit/UICellAccessory.h>
#import <UIKit/UICollectionViewCell.h>
@class UILayoutGuide;
@interface UICollectionViewListCell : UICollectionViewCell
- (UIListContentConfiguration *)defaultContentConfiguration;
@property (nonatomic) NSInteger indentationLevel;
@property (nonatomic) CGFloat indentationWidth;
@property (nonatomic) BOOL indentsAccessories;
@property (nonatomic, copy) NSArray<UICellAccessory *> *accessories;
@property (nonatomic, readonly) UILayoutGuide *separatorLayoutGuide;
@end
#endif
