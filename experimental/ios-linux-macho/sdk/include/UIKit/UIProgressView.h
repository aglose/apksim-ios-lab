#ifndef APX_UIPROGRESSVIEW_H
#define APX_UIPROGRESSVIEW_H
#import <UIKit/UIView.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
typedef NS_ENUM(NSInteger, UIProgressViewStyle) { UIProgressViewStyleDefault, UIProgressViewStyleBar };
@interface UIProgressView : UIView <NSCoding>
- (instancetype)initWithProgressViewStyle:(UIProgressViewStyle)style;
@property (nonatomic) UIProgressViewStyle progressViewStyle;
@property (nonatomic) float progress;
@property (nonatomic, strong) UIColor *progressTintColor, *trackTintColor;
@property (nonatomic, strong) UIImage *progressImage, *trackImage;
- (void)setProgress:(float)progress animated:(BOOL)animated;
@property (nonatomic, strong) NSProgress *observedProgress;
@end
#endif
