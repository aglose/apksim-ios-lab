#ifndef APX_UISWITCH_H
#define APX_UISWITCH_H
#import <UIKit/UIControl.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
typedef NS_ENUM(NSInteger, UISwitchStyle) { UISwitchStyleAutomatic = 0, UISwitchStyleCheckbox, UISwitchStyleSliding };
@interface UISwitch : UIControl <NSCoding>
@property (nonatomic, strong) UIColor *onTintColor, *thumbTintColor;
@property (nonatomic, strong) UIImage *onImage, *offImage;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, readonly) UISwitchStyle style;
@property (nonatomic) UISwitchStyle preferredStyle;
@property (nonatomic, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end
#endif
