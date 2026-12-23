#ifndef APX_UIAPPEARANCE_H
#define APX_UIAPPEARANCE_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
#ifndef UI_APPEARANCE_SELECTOR
#define UI_APPEARANCE_SELECTOR
#endif
@class UITraitCollection;
@protocol UIAppearanceContainer <NSObject>
@end
@protocol UIAppearance <NSObject>
+ (instancetype)appearance;
+ (instancetype)appearanceWhenContainedInInstancesOfClasses:(NSArray<Class<UIAppearanceContainer>> *)containerTypes;
+ (instancetype)appearanceForTraitCollection:(UITraitCollection *)trait;
+ (instancetype)appearanceForTraitCollection:(UITraitCollection *)trait
      whenContainedInInstancesOfClasses:(NSArray<Class<UIAppearanceContainer>> *)containerTypes;
@end
#import <UIKit/UIView.h>
@interface UIView (UIAppearance) <UIAppearance, UIAppearanceContainer>
@end
#endif
