#ifndef UIIMAGE_H
#define UIIMAGE_H
#import <CoreGraphics/CoreGraphics.h>
#import <CoreImage/CoreImage.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIColor.h>
#import <UIKit/UIFont.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/UIImageConfiguration.h>
@class UIGraphicsImageRendererFormat, UIImageAsset, UITraitCollection;

typedef NS_ENUM(NSInteger, UIImageOrientation) {
  UIImageOrientationUp,
  UIImageOrientationDown,
  UIImageOrientationLeft,
  UIImageOrientationRight,
  UIImageOrientationUpMirrored,
  UIImageOrientationDownMirrored,
  UIImageOrientationLeftMirrored,
  UIImageOrientationRightMirrored,
};
typedef NS_ENUM(NSInteger, UIImageResizingMode) { UIImageResizingModeTile = 0, UIImageResizingModeStretch = 1 };
typedef NS_ENUM(NSInteger, UIImageRenderingMode) {
  UIImageRenderingModeAutomatic,
  UIImageRenderingModeAlwaysOriginal,
  UIImageRenderingModeAlwaysTemplate,
};

@interface UIImage : NSObject <NSSecureCoding>
+ (UIImage *)systemImageNamed:(NSString *)name;
+ (UIImage *)systemImageNamed:(NSString *)name withConfiguration:(UIImageConfiguration *)configuration;
+ (UIImage *)systemImageNamed:(NSString *)name compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
+ (UIImage *)imageNamed:(NSString *)name;
+ (UIImage *)imageNamed:(NSString *)name
                 inBundle:(NSBundle *)bundle
        withConfiguration:(UIImageConfiguration *)configuration;
+ (UIImage *)imageNamed:(NSString *)name
                         inBundle:(NSBundle *)bundle
    compatibleWithTraitCollection:(UITraitCollection *)traitCollection;
+ (UIImage *)imageWithContentsOfFile:(NSString *)path;
+ (UIImage *)imageWithData:(NSData *)data;
+ (UIImage *)imageWithData:(NSData *)data scale:(CGFloat)scale;
+ (UIImage *)imageWithCGImage:(CGImageRef)cgImage;
+ (UIImage *)imageWithCGImage:(CGImageRef)cgImage scale:(CGFloat)scale orientation:(UIImageOrientation)orientation;
+ (UIImage *)imageWithCIImage:(CIImage *)ciImage;
+ (UIImage *)imageWithCIImage:(CIImage *)ciImage scale:(CGFloat)scale orientation:(UIImageOrientation)orientation;
+ (UIImage *)animatedImageNamed:(NSString *)name duration:(NSTimeInterval)duration;
+ (UIImage *)animatedResizableImageNamed:(NSString *)name
                               capInsets:(UIEdgeInsets)capInsets
                                duration:(NSTimeInterval)duration;
+ (UIImage *)animatedImageWithImages:(NSArray<UIImage *> *)images duration:(NSTimeInterval)duration;
- (instancetype)initWithContentsOfFile:(NSString *)path;
- (instancetype)initWithData:(NSData *)data;
- (instancetype)initWithData:(NSData *)data scale:(CGFloat)scale;
- (instancetype)initWithCGImage:(CGImageRef)cgImage;
- (instancetype)initWithCGImage:(CGImageRef)cgImage scale:(CGFloat)scale orientation:(UIImageOrientation)orientation;
- (instancetype)initWithCIImage:(CIImage *)ciImage;
- (instancetype)initWithCIImage:(CIImage *)ciImage scale:(CGFloat)scale orientation:(UIImageOrientation)orientation;
@property(nonatomic, readonly) CGSize size;
@property(nonatomic, readonly) CIImage *CIImage;  // nil when it was made from anything else
@property(nonatomic, readonly) CGImageRef CGImage;
- (CGImageRef)CGImage NS_RETURNS_INNER_POINTER CF_RETURNS_NOT_RETAINED;  // ARC keeps the owner alive while it is used
@property(nonatomic, readonly) UIImageOrientation imageOrientation;
@property(nonatomic, readonly) CGFloat scale;
@property(nonatomic, readonly) BOOL isHighDynamicRange;
@property(nonatomic, readonly, getter=isSymbolImage) BOOL symbolImage;
@property(nonatomic, readonly) NSArray<UIImage *> *images;
@property(nonatomic, readonly) NSTimeInterval duration;
- (void)drawAtPoint:(CGPoint)point;
- (void)drawAtPoint:(CGPoint)point blendMode:(CGBlendMode)blendMode alpha:(CGFloat)alpha;
- (void)drawInRect:(CGRect)rect;
- (void)drawInRect:(CGRect)rect blendMode:(CGBlendMode)blendMode alpha:(CGFloat)alpha;
- (void)drawAsPatternInRect:(CGRect)rect;
- (UIImage *)resizableImageWithCapInsets:(UIEdgeInsets)capInsets;
- (UIImage *)resizableImageWithCapInsets:(UIEdgeInsets)capInsets resizingMode:(UIImageResizingMode)resizingMode;
@property(nonatomic, readonly) UIEdgeInsets capInsets;
@property(nonatomic, readonly) UIImageResizingMode resizingMode;
- (UIImage *)stretchableImageWithLeftCapWidth:(NSInteger)leftCapWidth topCapHeight:(NSInteger)topCapHeight;
@property(nonatomic, readonly) NSInteger leftCapWidth, topCapHeight;
- (UIImage *)imageWithAlignmentRectInsets:(UIEdgeInsets)alignmentInsets;
@property(nonatomic, readonly) UIEdgeInsets alignmentRectInsets;
- (UIImage *)imageWithRenderingMode:(UIImageRenderingMode)renderingMode;
@property(nonatomic, readonly) UIImageRenderingMode renderingMode;
@property(nonatomic, readonly) UIGraphicsImageRendererFormat *imageRendererFormat;
@property(nonatomic, readonly, copy) UITraitCollection *traitCollection;
@property(nonatomic, readonly) UIImageAsset *imageAsset;
- (UIImage *)imageFlippedForRightToLeftLayoutDirection;
@property(nonatomic, readonly) BOOL flipsForRightToLeftLayoutDirection;
- (UIImage *)imageWithHorizontallyFlippedOrientation;
@property(nonatomic, readonly) CGFloat baselineOffsetFromBottom;
@property(nonatomic, readonly) BOOL hasBaseline;
- (UIImage *)imageWithBaselineOffsetFromBottom:(CGFloat)baselineOffset;
- (UIImage *)imageWithoutBaseline;
@property(nonatomic, copy, readonly) UIImageConfiguration *configuration;
@property(nonatomic, copy, readonly) UIImageSymbolConfiguration *symbolConfiguration;
- (UIImage *)imageWithConfiguration:(UIImageConfiguration *)configuration;
- (UIImage *)imageByApplyingSymbolConfiguration:(UIImageSymbolConfiguration *)configuration;
- (UIImage *)imageWithTintColor:(UIColor *)color;
- (UIImage *)imageWithTintColor:(UIColor *)color renderingMode:(UIImageRenderingMode)renderingMode;
- (UIImage *)imageByPreparingForDisplay;
- (void)prepareForDisplayWithCompletionHandler:(void (^)(UIImage *image))completionHandler;
- (UIImage *)imageByPreparingThumbnailOfSize:(CGSize)size;
- (void)prepareThumbnailOfSize:(CGSize)size completionHandler:(void (^)(UIImage *image))completionHandler;
@property(class, readonly, strong) UIImage *actionsImage, *addImage, *removeImage, *checkmarkImage, *strokedCheckmarkImage;
@end

UIKIT_EXTERN NSData *UIImagePNGRepresentation(UIImage *image);
UIKIT_EXTERN NSData *UIImageJPEGRepresentation(UIImage *image, CGFloat compressionQuality);
UIKIT_EXTERN void UIImageWriteToSavedPhotosAlbum(UIImage *image, id completionTarget, SEL completionSelector,
                                                 void *contextInfo);
#if __has_include(<CoreImage/CIImage.h>)
#import <CoreImage/CIImage.h>
#import <CoreImage/CIColor.h>
@interface CIImage (UIKitAdditions)
- (instancetype)initWithImage:(UIImage *)image;
- (instancetype)initWithImage:(UIImage *)image options:(NSDictionary<CIImageOption, id> *)options;
@end
#endif
#endif
