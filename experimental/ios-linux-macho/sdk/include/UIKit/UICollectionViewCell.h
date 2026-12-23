#ifndef APX_UICOLLECTIONVIEWCELL_H
#define APX_UICOLLECTIONVIEWCELL_H
#import <UIKit/UIView.h>
#import <UIKit/UILabel.h>
#import <UIKit/UIGestureRecognizer.h>
#import <UIKit/UICollectionViewLayout.h>
#import <UIKit/UIContentConfiguration.h>
@class UICollectionViewCell;
@interface UICollectionReusableView : UIView
@property (nonatomic, readonly, copy) NSString *reuseIdentifier;
- (void)prepareForReuse;
- (void)applyLayoutAttributes:(UICollectionViewLayoutAttributes *)layoutAttributes;
- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes *)attributes;
@end
typedef void (^UICollectionViewCellConfigurationUpdateHandler)(__kindof UICollectionViewCell *cell,
                                                               UICellConfigurationState *state);
@interface UICollectionViewCell : UICollectionReusableView <UIGestureRecognizerDelegate>
@property (nonatomic, readonly) UICellConfigurationState *configurationState;
- (void)setNeedsUpdateConfiguration;
- (void)updateConfigurationUsingState:(UICellConfigurationState *)state;
@property (nonatomic, copy) UICollectionViewCellConfigurationUpdateHandler configurationUpdateHandler;
@property (nonatomic, copy) id<UIContentConfiguration> contentConfiguration;
@property (nonatomic) BOOL automaticallyUpdatesContentConfiguration;
@property (nonatomic, readonly) UIView *contentView;
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, getter=isHighlighted) BOOL highlighted;
@property (nonatomic, copy) UIBackgroundConfiguration *backgroundConfiguration;
@property (nonatomic, strong) UIView *backgroundView, *selectedBackgroundView;
@end
@interface UICellAccessory : NSObject <NSCopying>
@end
@interface UICellAccessoryDisclosureIndicator : UICellAccessory
@end
@interface UICellAccessoryCheckmark : UICellAccessory
@end
@interface UICellAccessoryDelete : UICellAccessory
@end
@interface UICollectionViewListCell : UICollectionViewCell
- (UIListContentConfiguration *)defaultContentConfiguration;
@property (nonatomic) NSInteger indentationLevel;
@property (nonatomic) CGFloat indentationWidth;
@property (nonatomic, copy) NSArray<UICellAccessory *> *accessories;
@end
#endif
