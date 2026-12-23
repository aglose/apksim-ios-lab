#ifndef APX_UIEVENT_H
#define APX_UIEVENT_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@class UIWindow, UIView, UIGestureRecognizer, UITouch, UIKey;
typedef NS_ENUM(NSInteger, UIEventType) {
  UIEventTypeTouches, UIEventTypeMotion, UIEventTypeRemoteControl, UIEventTypePresses,
  UIEventTypeScroll = 10, UIEventTypeHover = 11, UIEventTypeTransform = 14
};
typedef NS_ENUM(NSInteger, UIEventSubtype) {
  UIEventSubtypeNone = 0, UIEventSubtypeMotionShake = 1, UIEventSubtypeRemoteControlPlay = 100,
  UIEventSubtypeRemoteControlPause = 101, UIEventSubtypeRemoteControlStop = 102,
  UIEventSubtypeRemoteControlTogglePlayPause = 103, UIEventSubtypeRemoteControlNextTrack = 104,
  UIEventSubtypeRemoteControlPreviousTrack = 105
};
typedef NS_OPTIONS(NSInteger, UIEventButtonMask) {
  UIEventButtonMaskPrimary = 1 << 0,
  UIEventButtonMaskSecondary = 1 << 1
};
typedef NS_OPTIONS(NSInteger, UIKeyModifierFlags) {
  UIKeyModifierAlphaShift = 1 << 16, UIKeyModifierShift = 1 << 17, UIKeyModifierControl = 1 << 18,
  UIKeyModifierAlternate = 1 << 19, UIKeyModifierCommand = 1 << 20, UIKeyModifierNumericPad = 1 << 21
};
@interface UIEvent : NSObject
@property(nonatomic, readonly) UIEventType type;
@property(nonatomic, readonly) UIEventSubtype subtype;
@property(nonatomic, readonly) NSTimeInterval timestamp;
@property(nonatomic, readonly) UIKeyModifierFlags modifierFlags;
@property(nonatomic, readonly) UIEventButtonMask buttonMask;
@property(nonatomic, readonly, strong) NSSet<UITouch *> *allTouches;
- (NSSet<UITouch *> *)touchesForWindow:(UIWindow *)window;
- (NSSet<UITouch *> *)touchesForView:(UIView *)view;
- (NSSet<UITouch *> *)touchesForGestureRecognizer:(UIGestureRecognizer *)gesture;
- (NSArray<UITouch *> *)coalescedTouchesForTouch:(UITouch *)touch;
- (NSArray<UITouch *> *)predictedTouchesForTouch:(UITouch *)touch;
@end

typedef NS_ENUM(NSInteger, UIPressPhase) {
  UIPressPhaseBegan, UIPressPhaseChanged, UIPressPhaseStationary, UIPressPhaseEnded, UIPressPhaseCancelled
};
typedef NS_ENUM(NSInteger, UIPressType) {
  UIPressTypeUpArrow, UIPressTypeDownArrow, UIPressTypeLeftArrow, UIPressTypeRightArrow, UIPressTypeSelect,
  UIPressTypeMenu, UIPressTypePlayPause
};
@interface UIPress : NSObject
@property(nonatomic, readonly) NSTimeInterval timestamp;
@property(nonatomic, readonly) UIPressPhase phase;
@property(nonatomic, readonly) UIPressType type;
@property(nonatomic, readonly, strong) UIWindow *window;
@property(nonatomic, readonly, strong) id responder;
@property(nonatomic, readonly, copy) NSArray<UIGestureRecognizer *> *gestureRecognizers;
@property(nonatomic, readonly) CGFloat force;
@property(nonatomic, readonly) UIKey *key;
@end
@interface UIPressesEvent : UIEvent
@property(nonatomic, readonly) NSSet<UIPress *> *allPresses;
- (NSSet<UIPress *> *)pressesForGestureRecognizer:(UIGestureRecognizer *)gesture;
@end
#endif
