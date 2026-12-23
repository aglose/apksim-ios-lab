#ifndef APX_UIKEYCOMMAND_H
#define APX_UIKEYCOMMAND_H
#import <UIKit/UICommand.h>
#import <UIKit/UIEvent.h>
#import <UIKit/UIViewController.h>
@interface UIKeyCommand : UICommand
@property(nonatomic, readonly) NSString *input;
@property(nonatomic, readonly) UIKeyModifierFlags modifierFlags;
@property(nonatomic) BOOL wantsPriorityOverSystemBehavior;
@property(nonatomic) BOOL allowsAutomaticLocalization;
@property(nonatomic) BOOL allowsAutomaticMirroring;
+ (instancetype)commandWithTitle:(NSString *)title image:(UIImage *)image action:(SEL)action input:(NSString *)input
                   modifierFlags:(UIKeyModifierFlags)modifierFlags propertyList:(id)propertyList NS_REFINED_FOR_SWIFT;
+ (instancetype)commandWithTitle:(NSString *)title image:(UIImage *)image action:(SEL)action input:(NSString *)input
                   modifierFlags:(UIKeyModifierFlags)modifierFlags propertyList:(id)propertyList
                      alternates:(NSArray<UICommandAlternate *> *)alternates NS_REFINED_FOR_SWIFT;
+ (instancetype)keyCommandWithInput:(NSString *)input
                      modifierFlags:(UIKeyModifierFlags)modifierFlags
                             action:(SEL)action;
+ (instancetype)keyCommandWithInput:(NSString *)input modifierFlags:(UIKeyModifierFlags)modifierFlags action:(SEL)action
               discoverabilityTitle:(NSString *)discoverabilityTitle;
@end
@interface UIViewController (UIKeyCommand)
@property(nonatomic, readonly) BOOL performsActionsWhilePresentingModally;
- (void)addKeyCommand:(UIKeyCommand *)keyCommand;
- (void)removeKeyCommand:(UIKeyCommand *)keyCommand;
@end
#endif
