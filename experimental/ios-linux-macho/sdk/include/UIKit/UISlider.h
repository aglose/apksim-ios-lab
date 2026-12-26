#ifndef APX_UISLIDER_H
#define APX_UISLIDER_H
#import <UIKit/UIControl.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIImage.h>
NS_ASSUME_NONNULL_BEGIN
NS_SWIFT_UI_ACTOR
@interface UISlider : UIControl <NSCoding>
@property (nonatomic) float value;
@property (nonatomic) float minimumValue;
@property (nonatomic) float maximumValue;
@property(nonatomic, strong, nullable) UIImage *minimumValueImage;
@property(nonatomic, strong, nullable) UIImage *maximumValueImage;
@property (nonatomic, getter=isContinuous) BOOL continuous;
@property(nonatomic, strong, nullable) UIColor *minimumTrackTintColor;
@property(nonatomic, strong, nullable) UIColor *maximumTrackTintColor;
@property(nonatomic, strong, nullable) UIColor *thumbTintColor;
- (void)setValue:(float)value animated:(BOOL)animated;
- (void)setThumbImage:(nullable UIImage *)image forState:(UIControlState)state;
- (void)setMinimumTrackImage:(nullable UIImage *)image forState:(UIControlState)state;
- (void)setMaximumTrackImage:(nullable UIImage *)image forState:(UIControlState)state;
- (nullable UIImage *)thumbImageForState:(UIControlState)state;
- (nullable UIImage *)minimumTrackImageForState:(UIControlState)state;
- (nullable UIImage *)maximumTrackImageForState:(UIControlState)state;
@property(nonatomic, readonly, nullable) UIImage *currentThumbImage;
@property(nonatomic, readonly, nullable) UIImage *currentMinimumTrackImage;
@property(nonatomic, readonly, nullable) UIImage *currentMaximumTrackImage;
- (CGRect)minimumValueImageRectForBounds:(CGRect)bounds;
- (CGRect)maximumValueImageRectForBounds:(CGRect)bounds;
- (CGRect)trackRectForBounds:(CGRect)bounds;
- (CGRect)thumbRectForBounds:(CGRect)bounds trackRect:(CGRect)rect value:(float)value;
@end
NS_ASSUME_NONNULL_END
#endif
