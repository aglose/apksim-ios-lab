#ifndef APX_UITABLEVIEWCELL_H
#define APX_UITABLEVIEWCELL_H
#import <UIKit/UIView.h>
#import <UIKit/UILabel.h>
#import <UIKit/UIImageView.h>
#import <UIKit/UIGestureRecognizer.h>
#import <UIKit/UIContentConfiguration.h>
typedef NS_ENUM(NSInteger, UITableViewCellStyle) {
  UITableViewCellStyleDefault, UITableViewCellStyleValue1, UITableViewCellStyleValue2, UITableViewCellStyleSubtitle,
};
typedef NS_ENUM(NSInteger, UITableViewCellSeparatorStyle) {
  UITableViewCellSeparatorStyleNone, UITableViewCellSeparatorStyleSingleLine, UITableViewCellSeparatorStyleSingleLineEtched,
};
typedef NS_ENUM(NSInteger, UITableViewCellSelectionStyle) {
  UITableViewCellSelectionStyleNone, UITableViewCellSelectionStyleBlue, UITableViewCellSelectionStyleGray,
  UITableViewCellSelectionStyleDefault,
};
typedef NS_ENUM(NSInteger, UITableViewCellEditingStyle) {
  UITableViewCellEditingStyleNone, UITableViewCellEditingStyleDelete, UITableViewCellEditingStyleInsert,
};
typedef NS_ENUM(NSInteger, UITableViewCellAccessoryType) {
  UITableViewCellAccessoryNone, UITableViewCellAccessoryDisclosureIndicator, UITableViewCellAccessoryDetailDisclosureButton,
  UITableViewCellAccessoryCheckmark, UITableViewCellAccessoryDetailButton,
};
typedef NS_OPTIONS(NSUInteger, UITableViewCellStateMask) {
  UITableViewCellStateDefaultMask = 0, UITableViewCellStateShowingEditControlMask = 1 << 0,
  UITableViewCellStateShowingDeleteConfirmationMask = 1 << 1,
};
@class UITableViewCell;
typedef void (^UITableViewCellConfigurationUpdateHandler)(__kindof UITableViewCell *cell, UICellConfigurationState *state);
@interface UITableViewCell : UIView <NSCoding, UIGestureRecognizerDelegate>
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier;
- (instancetype)initWithCoder:(NSCoder *)coder;
@property (nonatomic, readonly) UICellConfigurationState *configurationState;
- (void)setNeedsUpdateConfiguration;
- (void)updateConfigurationUsingState:(UICellConfigurationState *)state;
@property (nonatomic, copy) UITableViewCellConfigurationUpdateHandler configurationUpdateHandler;
- (UIListContentConfiguration *)defaultContentConfiguration;
@property (nonatomic, copy) id<UIContentConfiguration> contentConfiguration;
@property (nonatomic) BOOL automaticallyUpdatesContentConfiguration;
@property (nonatomic, readonly, strong) UIView *contentView;
@property (nonatomic, readonly, strong) UIImageView *imageView;
@property (nonatomic, readonly, strong) UILabel *textLabel, *detailTextLabel;
@property (nonatomic, copy) UIBackgroundConfiguration *backgroundConfiguration;
@property (nonatomic) BOOL automaticallyUpdatesBackgroundConfiguration;
@property (nonatomic, strong) UIView *backgroundView, *selectedBackgroundView, *multipleSelectionBackgroundView;
@property (nonatomic, readonly, copy) NSString *reuseIdentifier;
- (instancetype)initWithFrame:(CGRect)frame reuseIdentifier:(NSString *)reuseIdentifier;
- (void)prepareForReuse;
@property (nonatomic) UITableViewCellSelectionStyle selectionStyle;
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, getter=isHighlighted) BOOL highlighted;
- (void)setSelected:(BOOL)selected animated:(BOOL)animated;
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated;
@property (nonatomic, readonly) UITableViewCellEditingStyle editingStyle;
@property (nonatomic) BOOL showsReorderControl, shouldIndentWhileEditing;
@property (nonatomic) UITableViewCellAccessoryType accessoryType, editingAccessoryType;
@property (nonatomic, strong) UIView *accessoryView, *editingAccessoryView;
@property (nonatomic) NSInteger indentationLevel;
@property (nonatomic) CGFloat indentationWidth;
@property (nonatomic) UIEdgeInsets separatorInset;
@property (nonatomic, getter=isEditing) BOOL editing;
- (void)setEditing:(BOOL)editing animated:(BOOL)animated;
@property (nonatomic, readonly) BOOL showingDeleteConfirmation;
- (void)willTransitionToState:(UITableViewCellStateMask)state;
- (void)didTransitionToState:(UITableViewCellStateMask)state;
@end
// From before iOS 3: the parts of the text label and the image view.
@interface UITableViewCell (UITableViewCellDeprecated)
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic) NSTextAlignment textAlignment;
@property (nonatomic, strong) UIColor *textColor, *selectedTextColor;
@property (nonatomic, strong) UIImage *image, *selectedImage;
@property (nonatomic) NSLineBreakMode lineBreakMode;
@end
#endif
