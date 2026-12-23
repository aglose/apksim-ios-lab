#ifndef APX_UIMENU_H
#define APX_UIMENU_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIImage, UIAction, UIMenu, UIViewController, UIMenuElement, UIView, UIPopoverPresentationController;
typedef NS_ENUM(NSInteger, UIMenuElementState) { UIMenuElementStateOff, UIMenuElementStateOn, UIMenuElementStateMixed };
typedef NS_OPTIONS(NSUInteger, UIMenuElementAttributes) {
  UIMenuElementAttributesDisabled = 1 << 0, UIMenuElementAttributesDestructive = 1 << 1, UIMenuElementAttributesHidden = 1 << 2,
  UIMenuElementAttributesKeepsMenuPresented = 1 << 3,
};
@interface UIMenuElement : NSObject <NSCopying>
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, readonly) UIImage *image;
@end
typedef NSString *UIActionIdentifier NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UIActionIdentifier const UIActionPasteAndMatchStyle;
typedef void (^UIActionHandler)(__kindof UIAction *action);
@interface UIAction : UIMenuElement
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) UIImage *image;
@property (nonatomic, copy) NSString *discoverabilityTitle;
@property (nonatomic, readonly) UIActionIdentifier identifier;
@property (nonatomic) UIMenuElementAttributes attributes;
@property (nonatomic) UIMenuElementState state;
@property (nonatomic, readonly) id sender;
+ (instancetype)actionWithHandler:(UIActionHandler)handler;
+ (instancetype)actionWithTitle:(NSString *)title image:(UIImage *)image identifier:(UIActionIdentifier)identifier
                        handler:(UIActionHandler)handler;
@end
typedef NSString *UIMenuIdentifier NS_TYPED_EXTENSIBLE_ENUM;
typedef NS_OPTIONS(NSUInteger, UIMenuOptions) {
  UIMenuOptionsDisplayInline = 1 << 0, UIMenuOptionsDestructive = 1 << 1, UIMenuOptionsSingleSelection = 1 << 5,
  UIMenuOptionsDisplayAsPalette = 1 << 7,
};
typedef NS_ENUM(NSInteger, UIMenuElementSize) {
  UIMenuElementSizeSmall, UIMenuElementSizeMedium, UIMenuElementSizeLarge, UIMenuElementSizeAutomatic = -1,
};
@interface UIMenu : UIMenuElement
@property (nonatomic, readonly) UIMenuIdentifier identifier;
@property (nonatomic, readonly) UIMenuOptions options;
@property (nonatomic) UIMenuElementSize preferredElementSize;
@property (nonatomic, readonly) NSArray<UIMenuElement *> *children;
@property (nonatomic, readonly) NSArray<UIMenuElement *> *selectedElements;
+ (UIMenu *)menuWithChildren:(NSArray<UIMenuElement *> *)children;
+ (UIMenu *)menuWithTitle:(NSString *)title children:(NSArray<UIMenuElement *> *)children;
+ (UIMenu *)menuWithTitle:(NSString *)title image:(UIImage *)image identifier:(UIMenuIdentifier)identifier
                  options:(UIMenuOptions)options children:(NSArray<UIMenuElement *> *)children;
- (UIMenu *)menuByReplacingChildren:(NSArray<UIMenuElement *> *)newChildren;
@end
@interface UIDeferredMenuElement : UIMenuElement
+ (instancetype)elementWithProvider:(void (^)(void (^completion)(NSArray<UIMenuElement *> *elements)))elementProvider;
+ (instancetype)elementWithUncachedProvider:(void (^)(void (^completion)(NSArray<UIMenuElement *> *elements)))elementProvider;
@end
// Context menus: configurations are kept, the long press that shows the menu is a gap.
@interface UIContextMenuConfiguration : NSObject
@property (nonatomic, readonly) id<NSCopying> identifier;
+ (instancetype)configurationWithIdentifier:(id<NSCopying>)identifier previewProvider:(UIViewController * (^)(void))previewProvider
                             actionProvider:(UIMenu * (^)(NSArray<UIMenuElement *> *suggestedActions))actionProvider;
@end
#endif
