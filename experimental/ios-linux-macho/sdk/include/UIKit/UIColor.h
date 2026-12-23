#ifndef UICOLOR_H
#define UICOLOR_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
#import <CoreImage/CIColor.h>
@class UIImage, UITraitCollection;

@interface UIColor : NSObject <NSSecureCoding, NSCopying>
+ (UIColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
+ (UIColor *)colorWithHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;
+ (UIColor *)colorWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (UIColor *)colorWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
+ (UIColor *)colorWithCGColor:(CGColorRef)cgColor;
+ (UIColor *)colorWithCIColor:(CIColor *)ciColor;
+ (UIColor *)colorWithPatternImage:(UIImage *)image;
+ (UIColor *)colorWithDynamicProvider:(UIColor * (^)(UITraitCollection *traitCollection))dynamicProvider;
+ (UIColor *)colorNamed:(NSString *)name;
+ (UIColor *)colorNamed:(NSString *)name
                inBundle:(NSBundle *)bundle
    compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
- (UIColor *)initWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
- (UIColor *)initWithHue:(CGFloat)hue saturation:(CGFloat)saturation brightness:(CGFloat)brightness alpha:(CGFloat)alpha;
- (UIColor *)initWithRed:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
- (UIColor *)initWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha;
- (UIColor *)initWithCGColor:(CGColorRef)cgColor;
- (UIColor *)initWithCIColor:(CIColor *)ciColor;
- (UIColor *)initWithPatternImage:(UIImage *)image;
- (UIColor *)initWithDynamicProvider:(UIColor * (^)(UITraitCollection *traitCollection))dynamicProvider;

@property(class, nonatomic, readonly) UIColor *blackColor, *darkGrayColor, *lightGrayColor, *whiteColor, *grayColor;
@property(class, nonatomic, readonly) UIColor *redColor, *greenColor, *blueColor, *cyanColor, *yellowColor;
@property(class, nonatomic, readonly) UIColor *magentaColor, *orangeColor, *purpleColor, *brownColor, *clearColor;

- (void)set;
- (void)setFill;
- (void)setStroke;
- (BOOL)getWhite:(CGFloat *)white alpha:(CGFloat *)alpha;
- (BOOL)getHue:(CGFloat *)hue saturation:(CGFloat *)saturation brightness:(CGFloat *)brightness alpha:(CGFloat *)alpha;
- (BOOL)getRed:(CGFloat *)red green:(CGFloat *)green blue:(CGFloat *)blue alpha:(CGFloat *)alpha;
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha;
- (UIColor *)resolvedColorWithTraitCollection:(UITraitCollection *)traitCollection;
@property(nonatomic, readonly) CGColorRef CGColor;
@property(nonatomic, readonly) CIColor *CIColor;  // raises for a color that was not made from one
- (CGColorRef)CGColor NS_RETURNS_INNER_POINTER CF_RETURNS_NOT_RETAINED;  // ARC keeps the owner alive while it is used
@end

@interface UIColor (UIColorSystemColors)
@property(class, nonatomic, readonly) UIColor *systemRedColor, *systemGreenColor, *systemBlueColor, *systemOrangeColor;
@property(class, nonatomic, readonly) UIColor *systemYellowColor, *systemPinkColor, *systemPurpleColor, *systemTealColor;
@property(class, nonatomic, readonly) UIColor *systemIndigoColor, *systemBrownColor, *systemMintColor, *systemCyanColor;
@property(class, nonatomic, readonly) UIColor *systemGrayColor, *systemGray2Color, *systemGray3Color, *systemGray4Color;
@property(class, nonatomic, readonly) UIColor *systemGray5Color, *systemGray6Color;
@property(class, nonatomic, readonly) UIColor *tintColor;
@property(class, nonatomic, readonly) UIColor *labelColor, *secondaryLabelColor, *tertiaryLabelColor, *quaternaryLabelColor;
@property(class, nonatomic, readonly) UIColor *linkColor, *placeholderTextColor, *separatorColor, *opaqueSeparatorColor;
@property(class, nonatomic, readonly) UIColor *systemBackgroundColor, *secondarySystemBackgroundColor;
@property(class, nonatomic, readonly) UIColor *tertiarySystemBackgroundColor;
@property(class, nonatomic, readonly) UIColor *systemGroupedBackgroundColor, *secondarySystemGroupedBackgroundColor;
@property(class, nonatomic, readonly) UIColor *tertiarySystemGroupedBackgroundColor;
@property(class, nonatomic, readonly) UIColor *systemFillColor, *secondarySystemFillColor, *tertiarySystemFillColor;
@property(class, nonatomic, readonly) UIColor *quaternarySystemFillColor;
@property(class, nonatomic, readonly) UIColor *lightTextColor, *darkTextColor;
@property(class, nonatomic, readonly) UIColor *groupTableViewBackgroundColor;
@property(class, nonatomic, readonly) UIColor *viewFlipsideBackgroundColor, *scrollViewTexturedBackgroundColor;
@property(class, nonatomic, readonly) UIColor *underPageBackgroundColor;
@end
@interface CIColor (UIKitAdditions)
- (instancetype)initWithColor:(UIColor *)color;
@end
#endif
