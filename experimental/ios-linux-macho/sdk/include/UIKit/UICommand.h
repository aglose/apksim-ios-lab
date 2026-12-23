#ifndef APX_UICOMMAND_H
#define APX_UICOMMAND_H
#import <UIKit/UIKitDefines.h>
#import <UIKit/UIEvent.h>
#import <UIKit/UIMenu.h>
@interface UICommandAlternate : NSObject <NSCopying>
@property(nonatomic, readonly) NSString *title;
@property(nonatomic, readonly) SEL action;
@property(nonatomic, readonly) UIKeyModifierFlags modifierFlags;
+ (instancetype)alternateWithTitle:(NSString *)title action:(SEL)action modifierFlags:(UIKeyModifierFlags)modifierFlags;
@end
@interface UICommand : UIMenuElement
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) UIImage *image;
@property(nonatomic, copy) NSString *discoverabilityTitle;
@property(nonatomic, readonly) SEL action;
@property(nonatomic, readonly) id propertyList;
@property(nonatomic) UIMenuElementAttributes attributes;
@property(nonatomic) UIMenuElementState state;
@property(nonatomic, readonly) NSArray<UICommandAlternate *> *alternates;
+ (instancetype)commandWithTitle:(NSString *)title image:(UIImage *)image action:(SEL)action
                    propertyList:(id)propertyList NS_REFINED_FOR_SWIFT;
+ (instancetype)commandWithTitle:(NSString *)title
                           image:(UIImage *)image
                          action:(SEL)action
                    propertyList:(id)propertyList
                      alternates:(NSArray<UICommandAlternate *> *)alternates NS_REFINED_FOR_SWIFT;
@end
#endif
