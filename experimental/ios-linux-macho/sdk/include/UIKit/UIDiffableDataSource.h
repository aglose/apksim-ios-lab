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
// The items of one section as an outline. Children of an item that is not expanded are not visible.
@interface NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> : NSObject <NSCopying>
@property (nonatomic, readonly) NSArray<ItemIdentifierType> *items, *rootItems, *visibleItems;
- (void)appendItems:(NSArray<ItemIdentifierType> *)items;
- (void)appendItems:(NSArray<ItemIdentifierType> *)items intoParentItem:(ItemIdentifierType)parentItem;
- (void)insertItems:(NSArray<ItemIdentifierType> *)items beforeItem:(ItemIdentifierType)beforeIdentifier;
- (void)insertItems:(NSArray<ItemIdentifierType> *)items afterItem:(ItemIdentifierType)afterIdentifier;
- (void)deleteItems:(NSArray<ItemIdentifierType> *)items;
- (void)deleteAllItems;
- (void)expandItems:(NSArray<ItemIdentifierType> *)items;
- (void)collapseItems:(NSArray<ItemIdentifierType> *)items;
- (void)replaceChildrenOfParentItem:(ItemIdentifierType)parentItem
                       withSnapshot:(NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshot;
- (void)insertSnapshot:(NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshot beforeItem:(ItemIdentifierType)item;
- (ItemIdentifierType)insertSnapshot:(NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshot
                           afterItem:(ItemIdentifierType)item;
- (BOOL)isExpanded:(ItemIdentifierType)item;
- (BOOL)isVisible:(ItemIdentifierType)item;
- (BOOL)containsItem:(ItemIdentifierType)item;
- (NSInteger)levelOfItem:(ItemIdentifierType)item;
- (NSInteger)indexOfItem:(ItemIdentifierType)item;
- (ItemIdentifierType)parentOfChildItem:(ItemIdentifierType)childItem;
- (NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshotOfParentItem:(ItemIdentifierType)parentItem;
- (NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshotOfParentItem:(ItemIdentifierType)parentItem
                                                              includingParentItem:(BOOL)includingParentItem;
- (NSString *)visualDescription;
@end
@interface NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType> : NSObject
@property (nonatomic, readonly) SectionIdentifierType sectionIdentifier;
@property (nonatomic, readonly) NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *initialSnapshot, *finalSnapshot;
@property (nonatomic, readonly) NSOrderedCollectionDifference<ItemIdentifierType> *difference;
@end
@interface NSDiffableDataSourceTransaction<SectionIdentifierType, ItemIdentifierType> : NSObject
@property (nonatomic, readonly) NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *initialSnapshot,
    *finalSnapshot;
@property (nonatomic, readonly) NSOrderedCollectionDifference<ItemIdentifierType> *difference;
@property (nonatomic, readonly)
    NSArray<NSDiffableDataSourceSectionTransaction<SectionIdentifierType, ItemIdentifierType> *> *sectionTransactions;
@end
@interface UICollectionViewDiffableDataSourceReorderingHandlers<SectionType, ItemType> : NSObject <NSCopying>
@property (nonatomic, copy) BOOL (^canReorderItemHandler)(ItemType item);
@property (nonatomic, copy) void (^willReorderHandler)(NSDiffableDataSourceTransaction<SectionType, ItemType> *transaction);
@property (nonatomic, copy) void (^didReorderHandler)(NSDiffableDataSourceTransaction<SectionType, ItemType> *transaction);
@end
@interface UICollectionViewDiffableDataSourceSectionSnapshotHandlers<ItemType> : NSObject <NSCopying>
@property (nonatomic, copy) BOOL (^shouldExpandItemHandler)(ItemType item);
@property (nonatomic, copy) void (^willExpandItemHandler)(ItemType item);
@property (nonatomic, copy) BOOL (^shouldCollapseItemHandler)(ItemType item);
@property (nonatomic, copy) void (^willCollapseItemHandler)(ItemType item);
@property (nonatomic, copy) NSDiffableDataSourceSectionSnapshot<ItemType> * (^snapshotForExpandingParentItemHandler)(
    ItemType item, NSDiffableDataSourceSectionSnapshot<ItemType> *currentChildSnapshot);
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
- (void)applySnapshotUsingReloadData:(NSDiffableDataSourceSnapshot<SectionIdentifierType, ItemIdentifierType> *)snapshot
                          completion:(void (^)(void))completion;
@property (nonatomic, copy) UICollectionViewDiffableDataSourceReorderingHandlers<SectionIdentifierType, ItemIdentifierType>
    *reorderingHandlers;
@property (nonatomic, copy) UICollectionViewDiffableDataSourceSectionSnapshotHandlers<ItemIdentifierType>
    *sectionSnapshotHandlers;
- (void)applySnapshot:(NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshot
               toSection:(SectionIdentifierType)sectionIdentifier
    animatingDifferences:(BOOL)animatingDifferences;
- (void)applySnapshot:(NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshot
               toSection:(SectionIdentifierType)sectionIdentifier
    animatingDifferences:(BOOL)animatingDifferences completion:(void (^)(void))completion;
- (NSDiffableDataSourceSectionSnapshot<ItemIdentifierType> *)snapshotForSection:(SectionIdentifierType)section;
- (ItemIdentifierType)itemIdentifierForIndexPath:(NSIndexPath *)indexPath;
- (NSIndexPath *)indexPathForItemIdentifier:(ItemIdentifierType)identifier;
- (SectionIdentifierType)sectionIdentifierForIndex:(NSInteger)index;
- (NSInteger)indexForSectionIdentifier:(SectionIdentifierType)identifier;
@end
#endif
