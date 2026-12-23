#ifndef APX_UISCENESESSION_H
#define APX_UISCENESESSION_H
#import <Foundation/Foundation.h>
#import <UIKit/UISceneDefinitions.h>
@class UIScene, UIStoryboard, UISceneConfiguration;
@interface UISceneConfiguration : NSObject <NSCopying>
+ (instancetype)configurationWithName:(NSString *)name sessionRole:(UISceneSessionRole)sessionRole;
- (instancetype)initWithName:(NSString *)name sessionRole:(UISceneSessionRole)sessionRole;
@property(nonatomic, readonly) NSString *name;
@property(nonatomic, readonly) UISceneSessionRole role;
@property(nonatomic) Class sceneClass;
@property(nonatomic) Class delegateClass;
@property(nonatomic, strong) UIStoryboard *storyboard;
@end
@interface UISceneSession : NSObject
@property(nonatomic, readonly) UIScene *scene;
@property(nonatomic, readonly) UISceneSessionRole role;
@property(nonatomic, readonly, copy) UISceneConfiguration *configuration;
@property(nonatomic, readonly) NSString *persistentIdentifier;
@property(nonatomic, strong) NSUserActivity *stateRestorationActivity;
@property(nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@end
@interface UISceneActivationRequestOptions : NSObject
@property(nonatomic, strong) UIScene *requestingScene;
@end
#endif
