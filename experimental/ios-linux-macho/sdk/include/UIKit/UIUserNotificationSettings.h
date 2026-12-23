#ifndef APX_UIUSERNOTIFICATIONSETTINGS_H
#define APX_UIUSERNOTIFICATIONSETTINGS_H
#import <UIKit/UIApplication.h>
typedef NS_OPTIONS(NSUInteger, UIUserNotificationType) {
  UIUserNotificationTypeNone = 0, UIUserNotificationTypeBadge = 1 << 0, UIUserNotificationTypeSound = 1 << 1,
  UIUserNotificationTypeAlert = 1 << 2,
};
typedef NS_ENUM(NSUInteger, UIUserNotificationActionBehavior) {
  UIUserNotificationActionBehaviorDefault, UIUserNotificationActionBehaviorTextInput,
};
typedef NS_ENUM(NSUInteger, UIUserNotificationActivationMode) {
  UIUserNotificationActivationModeForeground, UIUserNotificationActivationModeBackground,
};
typedef NS_ENUM(NSUInteger, UIUserNotificationActionContext) {
  UIUserNotificationActionContextDefault, UIUserNotificationActionContextMinimal,
};
UIKIT_EXTERN NSString *const UIUserNotificationTextInputActionButtonTitleKey, *const UIUserNotificationActionResponseTypedTextKey;
@interface UIUserNotificationAction : NSObject <NSCopying, NSMutableCopying, NSSecureCoding>
@property (nonatomic, copy, readonly) NSString *identifier, *title;
@property (nonatomic, readonly) UIUserNotificationActionBehavior behavior;
@property (nonatomic, copy, readonly) NSDictionary *parameters;
@property (nonatomic, readonly) UIUserNotificationActivationMode activationMode;
@property (nonatomic, readonly, getter=isAuthenticationRequired) BOOL authenticationRequired;
@property (nonatomic, readonly, getter=isDestructive) BOOL destructive;
@end
@interface UIMutableUserNotificationAction : UIUserNotificationAction
@property (nonatomic, copy) NSString *identifier, *title;
@property (nonatomic) UIUserNotificationActionBehavior behavior;
@property (nonatomic, copy) NSDictionary *parameters;
@property (nonatomic) UIUserNotificationActivationMode activationMode;
@property (nonatomic, getter=isAuthenticationRequired) BOOL authenticationRequired;
@property (nonatomic, getter=isDestructive) BOOL destructive;
@end
@interface UIUserNotificationCategory : NSObject <NSCopying, NSMutableCopying, NSSecureCoding>
@property (nonatomic, copy, readonly) NSString *identifier;
- (NSArray<UIUserNotificationAction *> *)actionsForContext:(UIUserNotificationActionContext)context;
@end
@interface UIMutableUserNotificationCategory : UIUserNotificationCategory
@property (nonatomic, copy) NSString *identifier;
- (void)setActions:(NSArray<UIUserNotificationAction *> *)actions forContext:(UIUserNotificationActionContext)context;
@end
@interface UIUserNotificationSettings : NSObject
+ (instancetype)settingsForTypes:(UIUserNotificationType)types categories:(NSSet<UIUserNotificationCategory *> *)categories;
@property (nonatomic, readonly) UIUserNotificationType types;
@property (nonatomic, copy, readonly) NSSet<UIUserNotificationCategory *> *categories;
@end
#endif
