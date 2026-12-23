#ifndef APX_UITEXTINPUTMODE_H
#define APX_UITEXTINPUTMODE_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
@interface UITextInputMode : NSObject <NSSecureCoding>
@property (nonatomic, readonly, strong) NSString *primaryLanguage;
+ (UITextInputMode *)currentInputMode;
@property (class, nonatomic, readonly) NSArray<UITextInputMode *> *activeInputModes;
@end
UIKIT_EXTERN NSNotificationName const UITextInputCurrentInputModeDidChangeNotification;
#endif
