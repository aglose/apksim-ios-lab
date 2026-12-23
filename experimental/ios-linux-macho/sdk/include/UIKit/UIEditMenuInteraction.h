#ifndef APX_UIEDITMENUINTERACTION_H
#define APX_UIEDITMENUINTERACTION_H
#import <CoreGraphics/CoreGraphics.h>
#import <UIKit/UIMenu.h>
#import <UIKit/UIView.h>
@class UIEditMenuInteraction;
typedef NS_ENUM(NSInteger, UIEditMenuArrowDirection) {
  UIEditMenuArrowDirectionAutomatic, UIEditMenuArrowDirectionUp, UIEditMenuArrowDirectionDown,
  UIEditMenuArrowDirectionLeft, UIEditMenuArrowDirectionRight,
};
@protocol UIEditMenuInteractionAnimating <NSObject>
- (void)addAnimations:(void (^)(void))animations;
- (void)addCompletion:(void (^)(void))completion;
@end
@interface UIEditMenuConfiguration : NSObject
@property (nonatomic, readonly, copy) id<NSCopying> identifier;
@property (nonatomic, readonly) CGPoint sourcePoint;
@property (nonatomic) UIEditMenuArrowDirection preferredArrowDirection;
+ (instancetype)configurationWithIdentifier:(id<NSCopying>)identifier sourcePoint:(CGPoint)sourcePoint;
@end
@protocol UIEditMenuInteractionDelegate <NSObject>
@optional
- (UIMenu *)editMenuInteraction:(UIEditMenuInteraction *)interaction
           menuForConfiguration:(UIEditMenuConfiguration *)configuration
               suggestedActions:(NSArray<UIMenuElement *> *)suggestedActions;
- (CGRect)editMenuInteraction:(UIEditMenuInteraction *)interaction
   targetRectForConfiguration:(UIEditMenuConfiguration *)configuration;
- (void)editMenuInteraction:(UIEditMenuInteraction *)interaction
    willPresentMenuForConfiguration:(UIEditMenuConfiguration *)configuration
                           animator:(id<UIEditMenuInteractionAnimating>)animator;
- (void)editMenuInteraction:(UIEditMenuInteraction *)interaction
    willDismissMenuForConfiguration:(UIEditMenuConfiguration *)configuration
                           animator:(id<UIEditMenuInteractionAnimating>)animator;
@end
@interface UIEditMenuInteraction : NSObject <UIInteraction>
@property (nonatomic, weak, readonly) id<UIEditMenuInteractionDelegate> delegate;
- (instancetype)initWithDelegate:(id<UIEditMenuInteractionDelegate>)delegate;
- (void)presentEditMenuWithConfiguration:(UIEditMenuConfiguration *)configuration;
- (void)dismissMenu;
- (void)reloadVisibleMenu;
- (void)updateVisibleMenuPositionAnimated:(BOOL)animated;
- (CGPoint)locationInView:(UIView *)view;
@end
#endif
