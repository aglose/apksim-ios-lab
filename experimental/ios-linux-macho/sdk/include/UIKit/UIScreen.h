#ifndef APX_UISCREEN_H
#define APX_UISCREEN_H
#import <UIKit/UIView.h>
typedef NS_ENUM(NSInteger, UIScreenOverscanCompensation) {
  UIScreenOverscanCompensationScale, UIScreenOverscanCompensationInsetBounds, UIScreenOverscanCompensationNone
};
@interface UIScreenMode : NSObject
@property(readonly, nonatomic) CGSize size;
@property(readonly, nonatomic) CGFloat pixelAspectRatio;
@end
@interface UIScreen : NSObject <UITraitEnvironment>
@property(class, nonatomic, readonly) NSArray<UIScreen *> *screens;
@property(class, nonatomic, readonly) UIScreen *mainScreen;
@property(nonatomic, readonly) CGRect bounds;
@property(nonatomic, readonly) CGFloat scale;
@property(nonatomic, readonly) CGRect applicationFrame;
@property(nonatomic, readonly) CGRect nativeBounds;
@property(nonatomic, readonly) CGFloat nativeScale;
@property(nonatomic, readonly, copy) NSArray<UIScreenMode *> *availableModes;
@property(nonatomic, readonly, strong) UIScreenMode *preferredMode;
@property(nonatomic, strong) UIScreenMode *currentMode;
@property(nonatomic, readonly, strong) UIScreen *mirroredScreen;
@property(nonatomic, readonly, getter=isCaptured) BOOL captured;
@property(nonatomic) CGFloat brightness;
@property(nonatomic) BOOL wantsSoftwareDimming;
@property(readonly, nonatomic) id<UICoordinateSpace> coordinateSpace;
@property(readonly, nonatomic) id<UICoordinateSpace> fixedCoordinateSpace;
@property(nonatomic, readonly) NSInteger maximumFramesPerSecond;
@property(nonatomic, readonly) CGFloat potentialEDRHeadroom, currentEDRHeadroom;  // 1: no extended range
- (CADisplayLink *)displayLinkWithTarget:(id)target selector:(SEL)sel;
- (UIView *)snapshotViewAfterScreenUpdates:(BOOL)afterUpdates;
@end
UIKIT_EXTERN NSNotificationName const UIScreenDidConnectNotification, UIScreenDidDisconnectNotification,
    UIScreenModeDidChangeNotification, UIScreenBrightnessDidChangeNotification, UIScreenCapturedDidChangeNotification;
#endif
