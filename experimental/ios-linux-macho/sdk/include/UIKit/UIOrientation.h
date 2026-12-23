#ifndef APX_UIORIENTATION_H
#define APX_UIORIENTATION_H
#import <Foundation/Foundation.h>
typedef NS_ENUM(NSInteger, UIDeviceOrientation) {
  UIDeviceOrientationUnknown, UIDeviceOrientationPortrait, UIDeviceOrientationPortraitUpsideDown,
  UIDeviceOrientationLandscapeLeft, UIDeviceOrientationLandscapeRight, UIDeviceOrientationFaceUp,
  UIDeviceOrientationFaceDown
};
typedef NS_ENUM(NSInteger, UIInterfaceOrientation) {
  UIInterfaceOrientationUnknown = UIDeviceOrientationUnknown,
  UIInterfaceOrientationPortrait = UIDeviceOrientationPortrait,
  UIInterfaceOrientationPortraitUpsideDown = UIDeviceOrientationPortraitUpsideDown,
  UIInterfaceOrientationLandscapeLeft = UIDeviceOrientationLandscapeRight,
  UIInterfaceOrientationLandscapeRight = UIDeviceOrientationLandscapeLeft
};
typedef NS_OPTIONS(NSUInteger, UIInterfaceOrientationMask) {
  UIInterfaceOrientationMaskPortrait = (1 << UIInterfaceOrientationPortrait),
  UIInterfaceOrientationMaskLandscapeLeft = (1 << UIInterfaceOrientationLandscapeLeft),
  UIInterfaceOrientationMaskLandscapeRight = (1 << UIInterfaceOrientationLandscapeRight),
  UIInterfaceOrientationMaskPortraitUpsideDown = (1 << UIInterfaceOrientationPortraitUpsideDown),
  UIInterfaceOrientationMaskLandscape = (UIInterfaceOrientationMaskLandscapeLeft | UIInterfaceOrientationMaskLandscapeRight),
  UIInterfaceOrientationMaskAll = (UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskLandscape |
                                   UIInterfaceOrientationMaskPortraitUpsideDown),
  UIInterfaceOrientationMaskAllButUpsideDown = (UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskLandscape)
};
#define UIDeviceOrientationIsPortrait(o) \
  ((BOOL)((o) == UIDeviceOrientationPortrait || (o) == UIDeviceOrientationPortraitUpsideDown))
#define UIDeviceOrientationIsLandscape(o) \
  ((BOOL)((o) == UIDeviceOrientationLandscapeLeft || (o) == UIDeviceOrientationLandscapeRight))
#define UIDeviceOrientationIsFlat(o) ((BOOL)((o) == UIDeviceOrientationFaceUp || (o) == UIDeviceOrientationFaceDown))
#define UIDeviceOrientationIsValidInterfaceOrientation(o) \
  ((BOOL)(UIDeviceOrientationIsPortrait(o) || UIDeviceOrientationIsLandscape(o)))
#define UIInterfaceOrientationIsPortrait(o) \
  ((BOOL)((o) == UIInterfaceOrientationPortrait || (o) == UIInterfaceOrientationPortraitUpsideDown))
#define UIInterfaceOrientationIsLandscape(o) \
  ((BOOL)((o) == UIInterfaceOrientationLandscapeLeft || (o) == UIInterfaceOrientationLandscapeRight))
#endif
