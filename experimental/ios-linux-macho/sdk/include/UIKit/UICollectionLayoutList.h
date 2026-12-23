#ifndef APX_UICOLLECTIONLAYOUTLIST_H
#define APX_UICOLLECTIONLAYOUTLIST_H
#import <UIKit/UICollectionViewCompositionalLayout.h>
typedef NS_ENUM(NSInteger, UICollectionLayoutListAppearance) {
  UICollectionLayoutListAppearancePlain, UICollectionLayoutListAppearanceGrouped, UICollectionLayoutListAppearanceInsetGrouped,
  UICollectionLayoutListAppearanceSidebar, UICollectionLayoutListAppearanceSidebarPlain,
};
typedef NS_ENUM(NSInteger, UICollectionLayoutListHeaderMode) {
  UICollectionLayoutListHeaderModeNone, UICollectionLayoutListHeaderModeSupplementary,
  UICollectionLayoutListHeaderModeFirstItemInSection,
};
typedef NS_ENUM(NSInteger, UICollectionLayoutListFooterMode) {
  UICollectionLayoutListFooterModeNone, UICollectionLayoutListFooterModeSupplementary,
};
typedef NS_ENUM(NSInteger, UIListSeparatorVisibility) {
  UIListSeparatorVisibilityAutomatic, UIListSeparatorVisibilityVisible, UIListSeparatorVisibilityHidden,
};
// An inset of this value is chosen by the list.
UIKIT_EXTERN const NSDirectionalEdgeInsets UIListSeparatorAutomaticInsets;
@interface UIListSeparatorConfiguration : NSObject <NSCopying>
- (instancetype)initWithListAppearance:(UICollectionLayoutListAppearance)listAppearance;
@property (nonatomic) UIListSeparatorVisibility topSeparatorVisibility, bottomSeparatorVisibility;
@property (nonatomic) NSDirectionalEdgeInsets topSeparatorInsets, bottomSeparatorInsets;
@property (nonatomic, strong) UIColor *color, *multipleSelectionColor;
@property (nonatomic, copy) UIVisualEffect *visualEffect;
@end
typedef UISwipeActionsConfiguration * (^UICollectionLayoutListSwipeActionsConfigurationProvider)(NSIndexPath *indexPath);
typedef UIListSeparatorConfiguration * (^UICollectionLayoutListItemSeparatorHandler)(
    NSIndexPath *indexPath, UIListSeparatorConfiguration *sectionSeparatorConfiguration);
@interface UICollectionLayoutListConfiguration : NSObject <NSCopying>
- (instancetype)initWithAppearance:(UICollectionLayoutListAppearance)appearance;
@property (nonatomic, readonly) UICollectionLayoutListAppearance appearance;
@property (nonatomic) BOOL showsSeparators;
@property (nonatomic, copy) UIListSeparatorConfiguration *separatorConfiguration;
@property (nonatomic, copy) UICollectionLayoutListItemSeparatorHandler itemSeparatorHandler;
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic) UICollectionLayoutListHeaderMode headerMode;
@property (nonatomic) UICollectionLayoutListFooterMode footerMode;
@property (nonatomic) CGFloat headerTopPadding;
@property (nonatomic, copy) UICollectionLayoutListSwipeActionsConfigurationProvider leadingSwipeActionsConfigurationProvider;
@property (nonatomic, copy) UICollectionLayoutListSwipeActionsConfigurationProvider trailingSwipeActionsConfigurationProvider;
@end
@interface NSCollectionLayoutSection (UICollectionLayoutListSection)
+ (instancetype)sectionWithListConfiguration:(UICollectionLayoutListConfiguration *)configuration
                           layoutEnvironment:(id<NSCollectionLayoutEnvironment>)layoutEnvironment;
@end
@interface UICollectionViewCompositionalLayout (UICollectionLayoutListSection)
+ (instancetype)layoutWithListConfiguration:(UICollectionLayoutListConfiguration *)configuration;
@end
#endif
