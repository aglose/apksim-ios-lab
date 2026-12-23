#ifndef APX_UICELLACCESSORY_H
#define APX_UICELLACCESSORY_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
#import <CoreGraphics/CoreGraphics.h>
@class UIColor, UIFont, UIView, UIMenu, UICellAccessory;
typedef NS_ENUM(NSInteger, UICellAccessoryDisplayedState) {
  UICellAccessoryDisplayedAlways, UICellAccessoryDisplayedWhenEditing, UICellAccessoryDisplayedWhenNotEditing,
};
UIKIT_EXTERN const CGFloat UICellAccessoryStandardDimension;
@interface UICellAccessory : NSObject <NSCopying, NSSecureCoding>
@property (nonatomic) UICellAccessoryDisplayedState displayedState;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic) CGFloat reservedLayoutWidth;
@property (nonatomic, strong) UIColor *tintColor;
@end
@interface UICellAccessoryDisclosureIndicator : UICellAccessory
@end
@interface UICellAccessoryCheckmark : UICellAccessory
@end
@interface UICellAccessoryDelete : UICellAccessory
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic, copy) void (^actionHandler)(void);
@end
@interface UICellAccessoryInsert : UICellAccessory
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic, copy) void (^actionHandler)(void);
@end
@interface UICellAccessoryReorder : UICellAccessory
@property (nonatomic) BOOL showsVerticalSeparator;
@end
@interface UICellAccessoryMultiselect : UICellAccessory
@property (nonatomic, strong) UIColor *backgroundColor;
@end
typedef NS_ENUM(NSInteger, UICellAccessoryOutlineDisclosureStyle) {
  UICellAccessoryOutlineDisclosureStyleAutomatic, UICellAccessoryOutlineDisclosureStyleHeader,
  UICellAccessoryOutlineDisclosureStyleCell,
};
@interface UICellAccessoryOutlineDisclosure : UICellAccessory
@property (nonatomic) UICellAccessoryOutlineDisclosureStyle style;
@property (nonatomic, copy) void (^actionHandler)(void);
@end
@interface UICellAccessoryLabel : UICellAccessory
- (instancetype)initWithText:(NSString *)text;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic) BOOL adjustsFontForContentSizeCategory;
@end
typedef NS_ENUM(NSInteger, UICellAccessoryPlacement) { UICellAccessoryPlacementLeading, UICellAccessoryPlacementTrailing };
typedef NSUInteger (^UICellAccessoryPosition)(NSArray<__kindof UICellAccessory *> *accessories);
UIKIT_EXTERN UICellAccessoryPosition UICellAccessoryPositionBeforeAccessoryOfClass(Class accessoryClass);
UIKIT_EXTERN UICellAccessoryPosition UICellAccessoryPositionAfterAccessoryOfClass(Class accessoryClass);
@interface UICellAccessoryCustomView : UICellAccessory
- (instancetype)initWithCustomView:(UIView *)customView placement:(UICellAccessoryPlacement)placement;
@property (nonatomic, readonly, strong) UIView *customView;
@property (nonatomic, readonly) UICellAccessoryPlacement placement;
@property (nonatomic) BOOL maintainsFixedSize;
@property (nonatomic, copy) UICellAccessoryPosition position;
@end
#endif
