#ifndef APX_UIFOCUS_H
#define APX_UIFOCUS_H
#import <UIKit/UIView.h>
NS_ASSUME_NONNULL_BEGIN
// Focus follows a keyboard or a remote control. A phone without either has no focus system.
@class UIFocusSystem;
NS_SWIFT_UI_ACTOR
@interface UIFocusSystem : NSObject
+ (instancetype)new NS_UNAVAILABLE;
- (instancetype)init NS_UNAVAILABLE;
@property (nonatomic, weak, readonly, nullable) id focusedItem;
+ (nullable UIFocusSystem *)focusSystemForEnvironment:(id)environment;
- (void)requestFocusUpdateToEnvironment:(id)environment;
- (void)updateFocusIfNeeded;
@end
NS_ASSUME_NONNULL_END
#endif
