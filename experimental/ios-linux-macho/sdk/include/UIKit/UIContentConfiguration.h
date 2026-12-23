#ifndef APX_UICONTENTCONFIGURATION_H
#define APX_UICONTENTCONFIGURATION_H
#import <UIKit/UIView.h>
#import <UIKit/UIButtonConfiguration.h>
#import <UIKit/UIFont.h>
#import <UIKit/NSText.h>
@protocol UIContentView, UIConfigurationState;
@protocol UIContentConfiguration <NSObject, NSCopying>
- (__kindof UIView<UIContentView> *)makeContentView;
- (instancetype)updatedConfigurationForState:(id<UIConfigurationState>)state;
@end
@protocol UIContentView <NSObject>
@property (nonatomic, copy) id<UIContentConfiguration> configuration;
@end
@protocol UIConfigurationState <NSObject, NSCopying>
@end
@interface UIViewConfigurationState : NSObject <UIConfigurationState>
@property (nonatomic, getter=isDisabled) BOOL disabled;
@property (nonatomic, getter=isHighlighted) BOOL highlighted;
@property (nonatomic, getter=isSelected) BOOL selected;
@property (nonatomic, getter=isFocused) BOOL focused;
@end
@interface UICellConfigurationState : UIViewConfigurationState
@property (nonatomic, getter=isEditing) BOOL editing;
@property (nonatomic, getter=isExpanded) BOOL expanded;
@property (nonatomic, getter=isSwiped) BOOL swiped;
@property (nonatomic, getter=isReordering) BOOL reordering;
@end
typedef NS_ENUM(NSInteger, UIListContentTextAlignment) {
  UIListContentTextAlignmentNatural, UIListContentTextAlignmentCenter, UIListContentTextAlignmentJustified,
};
typedef NS_ENUM(NSInteger, UIListContentTextTransform) {
  UIListContentTextTransformNone, UIListContentTextTransformUppercase, UIListContentTextTransformLowercase,
  UIListContentTextTransformCapitalized,
};
@interface UIListContentTextProperties : NSObject <NSCopying>
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) UIListContentTextAlignment alignment;
@property (nonatomic) NSLineBreakMode lineBreakMode;
@property (nonatomic) NSInteger numberOfLines;
@property (nonatomic) BOOL adjustsFontSizeToFitWidth;
@property (nonatomic) CGFloat minimumScaleFactor;
@property (nonatomic) BOOL adjustsFontForContentSizeCategory;
@property (nonatomic) BOOL showsExpansionTextWhenTruncated;
@property (nonatomic) UIListContentTextTransform transform;
@end
@interface UIListContentImageProperties : NSObject <NSCopying>
@property (nonatomic, copy) UIImageSymbolConfiguration *preferredSymbolConfiguration;
@property (nonatomic, strong) UIColor *tintColor;
@property (nonatomic) CGFloat cornerRadius;
@property (nonatomic) CGSize maximumSize, reservedLayoutSize;
@end
@interface UIListContentConfiguration : NSObject <UIContentConfiguration>
+ (instancetype)cellConfiguration;
+ (instancetype)subtitleCellConfiguration;
+ (instancetype)valueCellConfiguration;
+ (instancetype)plainHeaderConfiguration;
+ (instancetype)plainFooterConfiguration;
+ (instancetype)groupedHeaderConfiguration;
+ (instancetype)groupedFooterConfiguration;
+ (instancetype)sidebarCellConfiguration;
+ (instancetype)sidebarHeaderConfiguration;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, readonly) UIListContentImageProperties *imageProperties;
@property (nonatomic, copy) NSString *text, *secondaryText;
@property (nonatomic, copy) NSAttributedString *attributedText, *secondaryAttributedText;
@property (nonatomic, readonly) UIListContentTextProperties *textProperties, *secondaryTextProperties;
@property (nonatomic) NSDirectionalEdgeInsets directionalLayoutMargins;
@property (nonatomic) UIAxis axesPreservingSuperviewLayoutMargins;
@property (nonatomic) BOOL prefersSideBySideTextAndSecondaryText;
@property (nonatomic) CGFloat imageToTextPadding, textToSecondaryTextHorizontalPadding, textToSecondaryTextVerticalPadding;
@end
@interface UIListContentView : UIView <UIContentView>
- (instancetype)initWithConfiguration:(UIListContentConfiguration *)configuration;
@property (nonatomic, copy) UIListContentConfiguration *configuration;
@end
#endif
