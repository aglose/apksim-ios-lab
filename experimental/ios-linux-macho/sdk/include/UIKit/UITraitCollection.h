#ifndef APX_UITRAITCOLLECTION_H
#define APX_UITRAITCOLLECTION_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIInterface.h>
#import <UIKit/UIKitDefines.h>
#import <UIKit/UITouch.h>
NS_ASSUME_NONNULL_BEGIN
typedef NSString *UIContentSizeCategory NS_TYPED_ENUM;
@protocol UIMutableTraits
@property(nonatomic) UIUserInterfaceIdiom userInterfaceIdiom;
@property(nonatomic) UIUserInterfaceStyle userInterfaceStyle;
@property(nonatomic) UITraitEnvironmentLayoutDirection layoutDirection;
@property(nonatomic) CGFloat displayScale;
@property(nonatomic) UIUserInterfaceSizeClass horizontalSizeClass;
@property(nonatomic) UIUserInterfaceSizeClass verticalSizeClass;
@property(nonatomic) UIForceTouchCapability forceTouchCapability;
@property(nonatomic, copy) UIContentSizeCategory preferredContentSizeCategory;
@property(nonatomic) UIDisplayGamut displayGamut;
@property(nonatomic) UIAccessibilityContrast accessibilityContrast;
@property(nonatomic) UIUserInterfaceLevel userInterfaceLevel;
@property(nonatomic) UILegibilityWeight legibilityWeight;
@property(nonatomic) UIUserInterfaceActiveAppearance activeAppearance;
@end
@interface UITraitCollection : NSObject <NSCopying, NSSecureCoding>
- (BOOL)containsTraitsInCollection:(nullable UITraitCollection *)trait;
+ (UITraitCollection *)traitCollectionWithTraitsFromCollections:(NSArray<UITraitCollection *> *)traitCollections;
+ (UITraitCollection *)traitCollectionWithTraits:(void (^)(id<UIMutableTraits> mutableTraits))mutations NS_SWIFT_NAME(init(mutations:));
- (UITraitCollection *)traitCollectionByModifyingTraits:(void (^)(id<UIMutableTraits> mutableTraits))mutations
    NS_SWIFT_NAME(modifyingTraits(_:));
+ (UITraitCollection *)traitCollectionWithUserInterfaceIdiom:(UIUserInterfaceIdiom)idiom;
@property(nonatomic, readonly) UIUserInterfaceIdiom userInterfaceIdiom;
+ (UITraitCollection *)traitCollectionWithUserInterfaceStyle:(UIUserInterfaceStyle)userInterfaceStyle;
@property(nonatomic, readonly) UIUserInterfaceStyle userInterfaceStyle;
+ (UITraitCollection *)traitCollectionWithLayoutDirection:(UITraitEnvironmentLayoutDirection)layoutDirection;
@property(nonatomic, readonly) UITraitEnvironmentLayoutDirection layoutDirection;
+ (UITraitCollection *)traitCollectionWithDisplayScale:(CGFloat)scale;
@property(nonatomic, readonly) CGFloat displayScale;
+ (UITraitCollection *)traitCollectionWithHorizontalSizeClass:(UIUserInterfaceSizeClass)horizontalSizeClass;
@property(nonatomic, readonly) UIUserInterfaceSizeClass horizontalSizeClass;
+ (UITraitCollection *)traitCollectionWithVerticalSizeClass:(UIUserInterfaceSizeClass)verticalSizeClass;
@property(nonatomic, readonly) UIUserInterfaceSizeClass verticalSizeClass;
+ (UITraitCollection *)traitCollectionWithForceTouchCapability:(UIForceTouchCapability)capability;
@property(nonatomic, readonly) UIForceTouchCapability forceTouchCapability;
+ (UITraitCollection *)traitCollectionWithPreferredContentSizeCategory:(UIContentSizeCategory)category;
@property(nonatomic, copy, readonly) UIContentSizeCategory preferredContentSizeCategory;
+ (UITraitCollection *)traitCollectionWithDisplayGamut:(UIDisplayGamut)displayGamut;
@property(nonatomic, readonly) UIDisplayGamut displayGamut;
+ (UITraitCollection *)traitCollectionWithAccessibilityContrast:(UIAccessibilityContrast)accessibilityContrast;
@property(nonatomic, readonly) UIAccessibilityContrast accessibilityContrast;
+ (UITraitCollection *)traitCollectionWithUserInterfaceLevel:(UIUserInterfaceLevel)userInterfaceLevel;
@property(nonatomic, readonly) UIUserInterfaceLevel userInterfaceLevel;
+ (UITraitCollection *)traitCollectionWithLegibilityWeight:(UILegibilityWeight)legibilityWeight;
@property(nonatomic, readonly) UILegibilityWeight legibilityWeight;
+ (UITraitCollection *)traitCollectionWithActiveAppearance:(UIUserInterfaceActiveAppearance)appearance;
@property(nonatomic, readonly) UIUserInterfaceActiveAppearance activeAppearance;
@property(class, nonatomic, strong) UITraitCollection *currentTraitCollection;
- (void)performAsCurrentTraitCollection:(NS_NOESCAPE void (^)(void))actions NS_SWIFT_NAME(performAsCurrent(_:));
- (BOOL)hasDifferentColorAppearanceComparedToTraitCollection:(nullable UITraitCollection *)traitCollection
    NS_SWIFT_NAME(hasDifferentColorAppearance(comparedTo:));
@end
NS_SWIFT_UI_ACTOR
@protocol UITraitEnvironment <NSObject>
@property(nonatomic, readonly) UITraitCollection *traitCollection;
- (void)traitCollectionDidChange:(nullable UITraitCollection *)previousTraitCollection;
@end
NS_SWIFT_UI_ACTOR
@protocol UITraitChangeRegistration <NSObject, NSCopying>
@end
NS_SWIFT_UI_ACTOR
@protocol UITraitDefinition <NSObject>
@end
typedef Class<UITraitDefinition> UITrait;
typedef void (^UITraitChangeHandler)(__kindof id<UITraitEnvironment> traitEnvironment,
                                     UITraitCollection *previousCollection);
NS_SWIFT_UI_ACTOR
@protocol UITraitChangeObservable <NSObject>
- (id<UITraitChangeRegistration>)registerForTraitChanges:(NSArray<UITrait> *)traits
                                             withHandler:(UITraitChangeHandler)handler;
- (id<UITraitChangeRegistration>)registerForTraitChanges:(NSArray<UITrait> *)traits
                                              withTarget:(id)target
                                                  action:(SEL)action;
- (id<UITraitChangeRegistration>)registerForTraitChanges:(NSArray<UITrait> *)traits withAction:(SEL)action;
- (void)unregisterForTraitChanges:(id<UITraitChangeRegistration>)registration;
@end
NS_SWIFT_UI_ACTOR
@interface UITraitUserInterfaceStyle : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitHorizontalSizeClass : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitVerticalSizeClass : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitPreferredContentSizeCategory : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitLayoutDirection : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitDisplayScale : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitUserInterfaceLevel : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitLegibilityWeight : NSObject <UITraitDefinition>
@end
NS_SWIFT_UI_ACTOR
@interface UITraitAccessibilityContrast : NSObject <UITraitDefinition>
@end
UIKIT_EXTERN UIContentSizeCategory const UIContentSizeCategoryUnspecified, UIContentSizeCategoryExtraSmall,
    UIContentSizeCategorySmall, UIContentSizeCategoryMedium, UIContentSizeCategoryLarge,
    UIContentSizeCategoryExtraLarge, UIContentSizeCategoryExtraExtraLarge, UIContentSizeCategoryExtraExtraExtraLarge,
    UIContentSizeCategoryAccessibilityMedium, UIContentSizeCategoryAccessibilityLarge,
    UIContentSizeCategoryAccessibilityExtraLarge, UIContentSizeCategoryAccessibilityExtraExtraLarge,
    UIContentSizeCategoryAccessibilityExtraExtraExtraLarge;
UIKIT_EXTERN NSNotificationName const UIContentSizeCategoryDidChangeNotification NS_SWIFT_NAME(UIContentSizeCategory.didChangeNotification);
UIKIT_EXTERN NSString *const UIContentSizeCategoryNewValueKey NS_SWIFT_NAME(UIContentSizeCategory.newValueUserInfoKey);
UIKIT_EXTERN BOOL UIContentSizeCategoryIsAccessibilityCategory(UIContentSizeCategory category) NS_REFINED_FOR_SWIFT;
UIKIT_EXTERN NSComparisonResult UIContentSizeCategoryCompareToCategory(UIContentSizeCategory lhs,
                                                                       UIContentSizeCategory rhs) NS_REFINED_FOR_SWIFT;
NS_ASSUME_NONNULL_END
#endif
