#ifndef APX_UISCENE_H
#define APX_UISCENE_H
#import <UIKit/UIResponder.h>
#import <UIKit/UISceneDefinitions.h>
@class UIScene, UISceneSession, UISceneConnectionOptions, UIOpenURLContext, UISceneActivationConditions, NSUserActivity,
    UISceneOpenExternalURLOptions, UIApplicationShortcutItem;
@protocol UISceneDelegate;
@interface UISceneOpenExternalURLOptions : NSObject
@property(nonatomic) BOOL universalLinksOnly;
@end
@interface UISceneOpenURLOptions : NSObject
@property(nonatomic, readonly) NSString *sourceApplication;
@property(nonatomic, readonly) id annotation;
@property(nonatomic, readonly) BOOL openInPlace;
@end
@interface UIOpenURLContext : NSObject
@property(nonatomic, readonly, copy) NSURL *URL;
@property(nonatomic, readonly, strong) UISceneOpenURLOptions *options;
@end
@interface UISceneConnectionOptions : NSObject
@property(nonatomic, readonly, copy) NSSet<UIOpenURLContext *> *URLContexts;
@property(nonatomic, readonly) NSString *sourceApplication;
@property(nonatomic, readonly) NSString *handoffUserActivityType;
@property(nonatomic, readonly, copy) NSSet<NSUserActivity *> *userActivities;
@property(nonatomic, readonly) id notificationResponse;
@property(nonatomic, readonly) UIApplicationShortcutItem *shortcutItem;
@end
@interface UISceneActivationConditions : NSObject
@property(nonatomic, copy) NSPredicate *canActivateForTargetContentIdentifierPredicate;
@property(nonatomic, copy) NSPredicate *prefersToActivateForTargetContentIdentifierPredicate;
@end
@interface UIScene : UIResponder
- (instancetype)initWithSession:(UISceneSession *)session
              connectionOptions:(UISceneConnectionOptions *)connectionOptions;
@property(nonatomic, readonly) UISceneSession *session;
@property(nonatomic, strong) id<UISceneDelegate> delegate;
@property(nonatomic, readonly) UISceneActivationState activationState;
- (void)openURL:(NSURL *)url
              options:(UISceneOpenExternalURLOptions *)options
    completionHandler:(void (^)(BOOL success))completion;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *subtitle;
@property(nonatomic, strong) UISceneActivationConditions *activationConditions;
@end
@protocol UISceneDelegate <NSObject>
@optional
- (void)scene:(UIScene *)scene
    willConnectToSession:(UISceneSession *)session
                 options:(UISceneConnectionOptions *)connectionOptions;
- (void)sceneDidDisconnect:(UIScene *)scene;
- (void)sceneDidBecomeActive:(UIScene *)scene;
- (void)sceneWillResignActive:(UIScene *)scene;
- (void)sceneWillEnterForeground:(UIScene *)scene;
- (void)sceneDidEnterBackground:(UIScene *)scene;
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)URLContexts;
- (NSUserActivity *)stateRestorationActivityForScene:(UIScene *)scene;
- (void)scene:(UIScene *)scene restoreInteractionStateWithUserActivity:(NSUserActivity *)stateRestorationActivity;
- (void)scene:(UIScene *)scene willContinueUserActivityWithType:(NSString *)userActivityType;
- (void)scene:(UIScene *)scene continueUserActivity:(NSUserActivity *)userActivity;
- (void)scene:(UIScene *)scene
    didFailToContinueUserActivityWithType:(NSString *)userActivityType
                                    error:(NSError *)error;
- (void)scene:(UIScene *)scene didUpdateUserActivity:(NSUserActivity *)userActivity;
@end
UIKIT_EXTERN NSNotificationName const UISceneWillConnectNotification, UISceneDidDisconnectNotification,
    UISceneDidActivateNotification, UISceneWillDeactivateNotification, UISceneWillEnterForegroundNotification,
    UISceneDidEnterBackgroundNotification;
#endif
