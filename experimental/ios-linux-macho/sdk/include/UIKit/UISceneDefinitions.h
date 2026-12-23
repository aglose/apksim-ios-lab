#ifndef APX_UISCENEDEFINITIONS_H
#define APX_UISCENEDEFINITIONS_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
typedef NS_ENUM(NSInteger, UISceneActivationState) {
  UISceneActivationStateUnattached = -1,
  UISceneActivationStateForegroundActive,
  UISceneActivationStateForegroundInactive,
  UISceneActivationStateBackground
};
typedef NSString *UISceneSessionRole NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UISceneSessionRole const UIWindowSceneSessionRoleApplication, UIWindowSceneSessionRoleExternalDisplay;
#endif
