#ifndef UIFONTMETRICS_H
#define UIFONTMETRICS_H
#import <UIKit/UIFont.h>
@interface UIFontMetrics : NSObject
@property(class, readonly, strong) UIFontMetrics *defaultMetrics;
+ (instancetype)metricsForTextStyle:(UIFontTextStyle)textStyle;
- (instancetype)initForTextStyle:(UIFontTextStyle)textStyle;
- (UIFont *)scaledFontForFont:(UIFont *)font;
- (UIFont *)scaledFontForFont:(UIFont *)font maximumPointSize:(CGFloat)maximumPointSize;
- (UIFont *)scaledFontForFont:(UIFont *)font compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
- (UIFont *)scaledFontForFont:(UIFont *)font
                maximumPointSize:(CGFloat)maximumPointSize
    compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
- (CGFloat)scaledValueForValue:(CGFloat)value;
- (CGFloat)scaledValueForValue:(CGFloat)value compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
@end
#endif
