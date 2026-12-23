#ifndef APX_UIWINDOWSCENE_H
#define APX_UIWINDOWSCENE_H
#import <UIKit/UIInterface.h>
#import <UIKit/UIOrientation.h>
#import <UIKit/UIScene.h>
#import <UIKit/UITraitCollection.h>
#import <UIKit/UIView.h>
@class UIWindow, UIScreen, UIApplicationShortcutItem;
@interface UIStatusBarManager : NSObject
@property(nonatomic, readonly) UIStatusBarStyle statusBarStyle;
@property(nonatomic, readonly, getter=isStatusBarHidden) BOOL statusBarHidden;
@property(nonatomic, readonly) CGRect statusBarFrame;
@end
@interface UISceneSizeRestrictions : NSObject
@property(nonatomic) CGSize minimumSize, maximumSize;
@end
@interface UIWindowSceneGeometryPreferences : NSObject
@end
@interface UIWindowSceneGeometryPreferencesIOS : UIWindowSceneGeometryPreferences
- (instancetype)initWithInterfaceOrientations:(UIInterfaceOrientationMask)interfaceOrientations;
@property(nonatomic) UIInterfaceOrientationMask interfaceOrientations;
@end
@interface UIWindowScene : UIScene <UITraitEnvironment>
@property(nonatomic, readonly) UIScreen *screen;
@property(nonatomic, readonly) UIInterfaceOrientation interfaceOrientation;
@property(nonatomic, readonly) id<UICoordinateSpace> coordinateSpace;
@property(nonatomic, readonly) UITraitCollection *traitCollection;
@property(nonatomic, readonly) UIStatusBarManager *statusBarManager;
@property(nonatomic, readonly) NSArray<UIWindow *> *windows;
@property(nonatomic, readonly) UIWindow *keyWindow;
@property(nonatomic, readonly) UISceneSizeRestrictions *sizeRestrictions;
- (void)requestGeometryUpdateWithPreferences:(UIWindowSceneGeometryPreferences *)geometryPreferences
                                errorHandler:(void (^)(NSError *error))errorHandler;
@end
@protocol UIWindowSceneDelegate <UISceneDelegate>
@optional
@property(nonatomic, strong) UIWindow *window;
- (void)windowScene:(UIWindowScene *)windowScene
    didUpdateCoordinateSpace:(id<UICoordinateSpace>)previousCoordinateSpace
        interfaceOrientation:(UIInterfaceOrientation)previousInterfaceOrientation
             traitCollection:(UITraitCollection *)previousTraitCollection;
- (void)windowScene:(UIWindowScene *)windowScene
    performActionForShortcutItem:(UIApplicationShortcutItem *)shortcutItem
               completionHandler:(void (^)(BOOL succeeded))completionHandler;
@end
#endif
