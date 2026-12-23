#ifndef APX_UITOUCH_H
#define APX_UITOUCH_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIWindow, UIView, UIGestureRecognizer;
typedef NS_ENUM(NSInteger, UITouchPhase) {
  UITouchPhaseBegan, UITouchPhaseMoved, UITouchPhaseStationary, UITouchPhaseEnded, UITouchPhaseCancelled,
  UITouchPhaseRegionEntered, UITouchPhaseRegionMoved, UITouchPhaseRegionExited
};
typedef NS_ENUM(NSInteger, UIForceTouchCapability) {
  UIForceTouchCapabilityUnknown = 0, UIForceTouchCapabilityUnavailable = 1, UIForceTouchCapabilityAvailable = 2
};
typedef NS_ENUM(NSInteger, UITouchType) {
  UITouchTypeDirect, UITouchTypeIndirect, UITouchTypePencil, UITouchTypeStylus = UITouchTypePencil,
  UITouchTypeIndirectPointer
};
typedef NS_OPTIONS(NSInteger, UITouchProperties) {
  UITouchPropertyForce = 1 << 0, UITouchPropertyAzimuth = 1 << 1, UITouchPropertyAltitude = 1 << 2,
  UITouchPropertyLocation = 1 << 3
};
@interface UITouch : NSObject
@property(nonatomic, readonly) NSTimeInterval timestamp;
@property(nonatomic, readonly) UITouchPhase phase;
@property(nonatomic, readonly) NSUInteger tapCount;
@property(nonatomic, readonly) UITouchType type;
@property(nonatomic, readonly) CGFloat majorRadius;
@property(nonatomic, readonly) CGFloat majorRadiusTolerance;
@property(nonatomic, readonly, strong) UIWindow *window;
@property(nonatomic, readonly, strong) UIView *view;
@property(nonatomic, readonly, copy) NSArray<UIGestureRecognizer *> *gestureRecognizers;
- (CGPoint)locationInView:(UIView *)view;
- (CGPoint)previousLocationInView:(UIView *)view;
- (CGPoint)preciseLocationInView:(UIView *)view;
- (CGPoint)precisePreviousLocationInView:(UIView *)view;
@property(nonatomic, readonly) CGFloat force;
@property(nonatomic, readonly) CGFloat maximumPossibleForce;
- (CGFloat)azimuthAngleInView:(UIView *)view;
- (CGVector)azimuthUnitVectorInView:(UIView *)view;
@property(nonatomic, readonly) CGFloat altitudeAngle;
@property(nonatomic, readonly) NSNumber *estimationUpdateIndex;
@property(nonatomic, readonly) UITouchProperties estimatedProperties;
@property(nonatomic, readonly) UITouchProperties estimatedPropertiesExpectingUpdates;
@end
#endif
