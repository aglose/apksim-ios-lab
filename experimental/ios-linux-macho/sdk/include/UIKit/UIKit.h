#ifndef APX_UIKIT_H
#define APX_UIKIT_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKitDefines.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/UIInterface.h>
#import <UIKit/UIOrientation.h>
#import <UIKit/UIResponder.h>
#import <UIKit/UIEvent.h>
#import <UIKit/UITouch.h>
#import <UIKit/UITraitCollection.h>
#import <UIKit/UIView.h>
#import <UIKit/UIWindow.h>
#import <UIKit/UIScreen.h>
#import <UIKit/UIDevice.h>
#import <UIKit/UIApplication.h>
#import <UIKit/UIScene.h>
#import <UIKit/UISceneSession.h>
#import <UIKit/UIWindowScene.h>
#import <UIKit/UIControl.h>
#import <UIKit/UIInteraction.h>
#import <UIKit/UIGestureRecognizer.h>
#import <UIKit/UIHoverGestureRecognizer.h>
#import <UIKit/UILongPressGestureRecognizer.h>
#import <UIKit/UIPanGestureRecognizer.h>
#import <UIKit/UIPinchGestureRecognizer.h>
#import <UIKit/UIRotationGestureRecognizer.h>
#import <UIKit/UIScreenEdgePanGestureRecognizer.h>
#import <UIKit/UISwipeGestureRecognizer.h>
#import <UIKit/UITapGestureRecognizer.h>
#import <UIKit/UIScrollView.h>
#import <UIKit/UIPasteboard.h>
#import <UIKit/UITimingCurveProvider.h>
#import <UIKit/UIViewAnimating.h>
#import <UIKit/UIViewPropertyAnimator.h>
#import <UIKit/UIFeedbackGenerator.h>
#import <UIKit/UIMotionEffect.h>
#import <UIKit/UIAccessibility.h>
#import <UIKit/UIAccessibilityElement.h>
// The other parts of UIKit (graphics, controls), guarded while they are being written.
#if __has_include(<UIKit/UIColor.h>)
#import <UIKit/UIColor.h>
#endif
#if __has_include(<UIKit/UIFont.h>)
#import <UIKit/UIFont.h>
#endif
#if __has_include(<UIKit/UIImage.h>)
#import <UIKit/UIImage.h>
#endif
#if __has_include(<UIKit/UIBezierPath.h>)
#import <UIKit/UIBezierPath.h>
#endif
#if __has_include(<UIKit/UIGraphics.h>)
#import <UIKit/UIGraphics.h>
#endif
#if __has_include(<UIKit/UIGraphicsImageRenderer.h>)
#import <UIKit/UIGraphicsImageRenderer.h>
#endif
#if __has_include(<UIKit/NSText.h>)
#import <UIKit/NSText.h>
#endif
#if __has_include(<UIKit/NSParagraphStyle.h>)
#import <UIKit/NSParagraphStyle.h>
#endif
#if __has_include(<UIKit/NSShadow.h>)
#import <UIKit/NSShadow.h>
#endif
#if __has_include(<UIKit/NSAttributedString.h>)
#import <UIKit/NSAttributedString.h>
#endif
#if __has_include(<UIKit/NSStringDrawing.h>)
#import <UIKit/NSStringDrawing.h>
#endif
#if __has_include(<UIKit/UIKitControls.h>)
#import <UIKit/UIKitControls.h>
#endif
#endif
