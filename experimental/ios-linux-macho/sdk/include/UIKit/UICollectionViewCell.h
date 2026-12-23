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
- (void)willTransitionFromLayout:(UICollectionViewLayout *)oldLayout toLayout:(UICollectionViewLayout *)newLayout;
- (void)didTransitionFromLayout:(UICollectionViewLayout *)oldLayout toLayout:(UICollectionViewLayout *)newLayout;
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
- (UIBackgroundConfiguration *)defaultBackgroundConfiguration;
@property (nonatomic, copy) UIBackgroundConfiguration *backgroundConfiguration;
@property (nonatomic) BOOL automaticallyUpdatesBackgroundConfiguration;
@property (nonatomic, strong) UIView *backgroundView, *selectedBackgroundView;
@end
#import <UIKit/UICollectionViewListCell.h>
#endif
