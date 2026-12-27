#ifndef APX_UIWINDOWSCENE_H
#define APX_UIWINDOWSCENE_H
#import <UIKit/UIInterface.h>
#import <UIKit/UIOrientation.h>
#import <UIKit/UIScene.h>
#import <UIKit/UITraitCollection.h>
#import <UIKit/UIView.h>
NS_ASSUME_NONNULL_BEGIN
@class UIWindow, UIScreen, UIApplicationShortcutItem;
NS_SWIFT_UI_ACTOR
@interface UIStatusBarManager : NSObject
@property(nonatomic, readonly) UIStatusBarStyle statusBarStyle;
@property(nonatomic, readonly, getter=isStatusBarHidden) BOOL statusBarHidden;
@property(nonatomic, readonly) CGRect statusBarFrame;
@end
NS_SWIFT_UI_ACTOR
@interface UISceneSizeRestrictions : NSObject
@property(nonatomic) CGSize minimumSize;
@property(nonatomic) CGSize maximumSize;
@end
NS_SWIFT_UI_ACTOR NS_SWIFT_NAME(UIWindowScene.GeometryPreferences)
@interface UIWindowSceneGeometryPreferences : NSObject
@end
NS_SWIFT_UI_ACTOR NS_SWIFT_NAME(UIWindowSceneGeometryPreferences.iOS)
@interface UIWindowSceneGeometryPreferencesIOS : UIWindowSceneGeometryPreferences
- (instancetype)initWithInterfaceOrientations:(UIInterfaceOrientationMask)interfaceOrientations;
@property(nonatomic) UIInterfaceOrientationMask interfaceOrientations;
@end
NS_SWIFT_UI_ACTOR
@interface UIWindowScene : UIScene <UITraitEnvironment, UITraitChangeObservable>
@property(nonatomic, readonly) id<UITraitOverrides> traitOverrides NS_REFINED_FOR_SWIFT;
@property(nonatomic, readonly) UIScreen *screen;
@property(nonatomic, readonly) UIInterfaceOrientation interfaceOrientation;
@property(nonatomic, readonly) id<UICoordinateSpace> coordinateSpace;
@property(nonatomic, readonly) UITraitCollection *traitCollection;
@property(nonatomic, readonly, nullable) UIStatusBarManager *statusBarManager;
@property(nonatomic, readonly) NSArray<UIWindow *> *windows;
@property(nonatomic, readonly, nullable) UIWindow *keyWindow;
@property(nonatomic, readonly, nullable) UISceneSizeRestrictions *sizeRestrictions;
- (void)requestGeometryUpdateWithPreferences:(UIWindowSceneGeometryPreferences *)geometryPreferences
                                errorHandler:(void (^_Nullable)(NSError *error))errorHandler
    NS_SWIFT_NAME(requestGeometryUpdate(_:errorHandler:));
@end
NS_SWIFT_UI_ACTOR
@protocol UIWindowSceneDelegate <UISceneDelegate>
@optional
@property(nonatomic, strong, nullable) UIWindow *window;
- (void)windowScene:(UIWindowScene *)windowScene
    didUpdateCoordinateSpace:(id<UICoordinateSpace>)previousCoordinateSpace
        interfaceOrientation:(UIInterfaceOrientation)previousInterfaceOrientation
             traitCollection:(UITraitCollection *)previousTraitCollection;
- (void)windowScene:(UIWindowScene *)windowScene
    performActionForShortcutItem:(UIApplicationShortcutItem *)shortcutItem
               completionHandler:(void (^)(BOOL succeeded))completionHandler;
@end
NS_ASSUME_NONNULL_END
#endif
