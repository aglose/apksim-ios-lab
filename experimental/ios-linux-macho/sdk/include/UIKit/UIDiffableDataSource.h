#ifndef APX_UIDIFFABLEDATASOURCE_H
#define APX_UIDIFFABLEDATASOURCE_H
#import <UIKit/UITableView.h>
@class UICollectionView, UICollectionViewCell, UICollectionReusableView;
@protocol UICollectionViewDataSource;
@interface NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> : NSObject <NSCopying>
@property (nonatomic, readonly) NSInteger numberOfItems, numberOfSections;
@property (nonatomic, readonly) NSArray<SectionIdentifierType> *sectionIdentifiers;
@property (nonatomic, readonly) NSArray<ItemIdentifierType> *itemIdentifiers;
@property (nonatomic, readonly) NSArray<SectionIdentifierType> *reloadedSectionIdentifiers;
@property (nonatomic, readonly) NSArray<ItemIdentifierType> *reloadedItemIdentifiers, *reconfiguredItemIdentifiers;
- (NSInteger)numberOfItemsInSection:(SectionIdentifierType)sectionIdentifier;
- (NSArray<ItemIdentifierType> *)itemIdentifiersInSectionWithIdentifier:(SectionIdentifierType)sectionIdentifier;
- (SectionIdentifierType)sectionIdentifierForSectionContainingItemIdentifier:(ItemIdentifierType)itemIdentifier;
- (NSInteger)indexOfItemIdentifier:(ItemIdentifierType)itemIdentifier;
- (NSInteger)indexOfSectionIdentifier:(SectionIdentifierType)sectionIdentifier;
- (void)appendItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers;
- (void)appendItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers
         intoSectionWithIdentifier:(SectionIdentifierType)sectionIdentifier;
- (void)insertItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers
          beforeItemWithIdentifier:(ItemIdentifierType)itemIdentifier;
- (void)insertItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers
           afterItemWithIdentifier:(ItemIdentifierType)itemIdentifier;
- (void)deleteItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers;
- (void)deleteAllItems;
- (void)moveItemWithIdentifier:(ItemIdentifierType)from beforeItemWithIdentifier:(ItemIdentifierType)to;
- (void)moveItemWithIdentifier:(ItemIdentifierType)from afterItemWithIdentifier:(ItemIdentifierType)to;
- (void)reloadItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers;
- (void)reconfigureItemsWithIdentifiers:(NSArray<ItemIdentifierType> *)identifiers;
- (void)appendSectionsWithIdentifiers:(NSArray *)sectionIdentifiers;
- (void)insertSectionsWithIdentifiers:(NSArray<SectionIdentifierType> *)identifiers
          beforeSectionWithIdentifier:(SectionIdentifierType)toSectionIdentifier;
- (void)insertSectionsWithIdentifiers:(NSArray<SectionIdentifierType> *)identifiers
           afterSectionWithIdentifier:(SectionIdentifierType)toSectionIdentifier;
- (void)deleteSectionsWithIdentifiers:(NSArray<SectionIdentifierType> *)sectionIdentifiers;
- (void)moveSectionWithIdentifier:(SectionIdentifierType)from beforeSectionWithIdentifier:(SectionIdentifierType)to;
- (void)moveSectionWithIdentifier:(SectionIdentifierType)from afterSectionWithIdentifier:(SectionIdentifierType)to;
- (void)reloadSectionsWithIdentifiers:(NSArray<SectionIdentifierType> *)sectionIdentifiers;
@end
typedef UITableViewCell * (^UITableViewDiffableDataSourceCellProvider)(UITableView *tableView, NSIndexPath *indexPath, id itemIdentifier);
@interface UITableViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType> : NSObject <UITableViewDataSource>
- (instancetype)initWithTableView:(UITableView *)tableView cellProvider:(UITableViewDiffableDataSourceCellProvider)cellProvider;
- (NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot;
- (void)applySnapshot:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
    animatingDifferences:(BOOL)animatingDifferences;
- (void)applySnapshot:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
    animatingDifferences:(BOOL)animatingDifferences completion:(void (^)(void))completion;
- (void)applySnapshotUsingReloadData:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot;
- (void)applySnapshotUsingReloadData:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
                          completion:(void (^)(void))completion;
- (ItemIdentifierType)itemIdentifierForIndexPath:(NSIndexPath *)indexPath;
- (NSIndexPath *)indexPathForItemIdentifier:(ItemIdentifierType)identifier;
- (SectionIdentifierType)sectionIdentifierForIndex:(NSInteger)index;
- (NSInteger)indexForSectionIdentifier:(SectionIdentifierType)identifier;
@property (nonatomic) UITableViewRowAnimation defaultRowAnimation;
@end
typedef UICollectionViewCell * (^UICollectionViewDiffableDataSourceCellProvider)(UICollectionView *collectionView,
                                                                                 NSIndexPath *indexPath, id itemIdentifier);
typedef UICollectionReusableView * (^UICollectionViewDiffableDataSourceSupplementaryViewProvider)(
    UICollectionView *collectionView, NSString *elementKind, NSIndexPath *indexPath);
@interface UICollectionViewDiffableDataSource<SectionIdentifierType, ItemIdentifierType> : NSObject <UICollectionViewDataSource>
- (instancetype)initWithCollectionView:(UICollectionView *)collectionView
                          cellProvider:(UICollectionViewDiffableDataSourceCellProvider)cellProvider;
@property (nonatomic, copy) UICollectionViewDiffableDataSourceSupplementaryViewProvider supplementaryViewProvider;
- (NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot;
- (void)applySnapshot:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
    animatingDifferences:(BOOL)animatingDifferences;
- (void)applySnapshot:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
    animatingDifferences:(BOOL)animatingDifferences completion:(void (^)(void))completion;
- (void)applySnapshotUsingReloadData:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot;
- (ItemIdentifierType)itemIdentifierForIndexPath:(NSIndexPath *)indexPath;
- (NSIndexPath *)indexPathForItemIdentifier:(ItemIdentifierType)identifier;
- (SectionIdentifierType)sectionIdentifierForIndex:(NSInteger)index;
- (NSInteger)indexForSectionIdentifier:(SectionIdentifierType)identifier;
@end
#endif
