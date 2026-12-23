#ifndef APX_UIACCESSIBILITY_H
#define APX_UIACCESSIBILITY_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIAccessibilityConstants.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/UIView.h>
@class UIBezierPath, UIAccessibilityCustomAction;
typedef NS_ENUM(NSInteger, UIAccessibilityNavigationStyle) {
  UIAccessibilityNavigationStyleAutomatic,
  UIAccessibilityNavigationStyleSeparate,
  UIAccessibilityNavigationStyleCombined
};
typedef NS_ENUM(NSInteger, UIAccessibilityContainerType) {
  UIAccessibilityContainerTypeNone, UIAccessibilityContainerTypeDataTable, UIAccessibilityContainerTypeList,
  UIAccessibilityContainerTypeLandmark, UIAccessibilityContainerTypeSemanticGroup
};
typedef NS_ENUM(NSInteger, UIAccessibilityScrollDirection) {
  UIAccessibilityScrollDirectionRight = 1, UIAccessibilityScrollDirectionLeft, UIAccessibilityScrollDirectionUp,
  UIAccessibilityScrollDirectionDown, UIAccessibilityScrollDirectionNext, UIAccessibilityScrollDirectionPrevious
};
UIKIT_EXTERN CGRect UIAccessibilityConvertFrameToScreenCoordinates(CGRect rect, UIView *view);
UIKIT_EXTERN UIBezierPath *UIAccessibilityConvertPathToScreenCoordinates(UIBezierPath *path, UIView *view);
@interface NSObject (UIAccessibility)
@property(nonatomic) BOOL isAccessibilityElement;
@property(nonatomic, copy) NSString *accessibilityLabel;
@property(nonatomic, copy) NSAttributedString *accessibilityAttributedLabel;
@property(nonatomic, copy) NSString *accessibilityHint;
@property(nonatomic, copy) NSAttributedString *accessibilityAttributedHint;
@property(nonatomic, copy) NSString *accessibilityValue;
@property(nonatomic, copy) NSAttributedString *accessibilityAttributedValue;
@property(nonatomic) UIAccessibilityTraits accessibilityTraits;
@property(nonatomic) CGRect accessibilityFrame;
@property(nonatomic, copy) UIBezierPath *accessibilityPath;
@property(nonatomic) CGPoint accessibilityActivationPoint;
@property(nonatomic, strong) NSString *accessibilityLanguage;
@property(nonatomic) BOOL accessibilityElementsHidden;
@property(nonatomic) BOOL accessibilityViewIsModal;
@property(nonatomic) BOOL shouldGroupAccessibilityChildren;
@property(nonatomic) UIAccessibilityNavigationStyle accessibilityNavigationStyle;
@property(nonatomic) BOOL accessibilityRespondsToUserInteraction;
@property(nonatomic, strong) NSArray<NSString *> *accessibilityUserInputLabels;
@property(nonatomic, copy) NSString *accessibilityTextualContext;
@end
@interface NSObject (UIAccessibilityContainer)
- (NSInteger)accessibilityElementCount;
- (id)accessibilityElementAtIndex:(NSInteger)index;
- (NSInteger)indexOfAccessibilityElement:(id)element;
@property(nonatomic, strong) NSArray *accessibilityElements;
@property(nonatomic) UIAccessibilityContainerType accessibilityContainerType;
@end
@interface NSObject (UIAccessibilityFocus)
- (void)accessibilityElementDidBecomeFocused;
- (void)accessibilityElementDidLoseFocus;
- (BOOL)accessibilityElementIsFocused;
@end
@interface NSObject (UIAccessibilityAction)
- (BOOL)accessibilityActivate;
- (void)accessibilityIncrement;
- (void)accessibilityDecrement;
- (BOOL)accessibilityScroll:(UIAccessibilityScrollDirection)direction;
- (BOOL)accessibilityPerformEscape;
- (BOOL)accessibilityPerformMagicTap;
@property(nonatomic, strong) NSArray<UIAccessibilityCustomAction *> *accessibilityCustomActions;
@end
@protocol UIAccessibilityIdentification <NSObject>
@property(nonatomic, copy) NSString *accessibilityIdentifier;
@end
@interface UIView (UIAccessibilityIdentification) <UIAccessibilityIdentification>
@property(nonatomic) BOOL accessibilityIgnoresInvertColors;
@property(nonatomic) BOOL showsLargeContentViewer;
@property(nonatomic, copy) NSString *largeContentTitle;
@end
typedef BOOL (^UIAccessibilityCustomActionHandler)(UIAccessibilityCustomAction *customAction);
@interface UIAccessibilityCustomAction : NSObject
- (instancetype)initWithName:(NSString *)name target:(id)target selector:(SEL)selector;
- (instancetype)initWithName:(NSString *)name actionHandler:(UIAccessibilityCustomActionHandler)actionHandler;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSAttributedString *attributedName;
@property(nonatomic, weak) id target;
@property(nonatomic, assign) SEL selector;
@property(nonatomic, copy) UIAccessibilityCustomActionHandler actionHandler;
@end
UIKIT_EXTERN void UIAccessibilityPostNotification(UIAccessibilityNotifications notification, id argument);
UIKIT_EXTERN BOOL UIAccessibilityIsVoiceOverRunning(void), UIAccessibilityIsMonoAudioEnabled(void),
    UIAccessibilityIsClosedCaptioningEnabled(void), UIAccessibilityIsInvertColorsEnabled(void),
    UIAccessibilityIsGuidedAccessEnabled(void), UIAccessibilityIsBoldTextEnabled(void),
    UIAccessibilityButtonShapesEnabled(void), UIAccessibilityIsGrayscaleEnabled(void),
    UIAccessibilityIsReduceTransparencyEnabled(void), UIAccessibilityIsReduceMotionEnabled(void),
    UIAccessibilityPrefersCrossFadeTransitions(void), UIAccessibilityIsVideoAutoplayEnabled(void),
    UIAccessibilityDarkerSystemColorsEnabled(void), UIAccessibilityIsSwitchControlRunning(void),
    UIAccessibilityIsSpeakSelectionEnabled(void), UIAccessibilityIsSpeakScreenEnabled(void),
    UIAccessibilityIsShakeToUndoEnabled(void), UIAccessibilityIsAssistiveTouchRunning(void),
    UIAccessibilityShouldDifferentiateWithoutColor(void), UIAccessibilityIsOnOffSwitchLabelsEnabled(void);
UIKIT_EXTERN id UIAccessibilityFocusedElement(NSString *assistiveTechnologyIdentifier);
#endif
