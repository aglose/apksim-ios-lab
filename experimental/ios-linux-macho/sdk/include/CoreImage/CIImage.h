#ifndef APX_CIIMAGE_H
#define APX_CIIMAGE_H
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/CGImageProperties.h>
@class CIColor, CIFilter;
NS_ASSUME_NONNULL_BEGIN
typedef int CIFormat;
FOUNDATION_EXPORT CIFormat kCIFormatARGB8, kCIFormatBGRA8, kCIFormatRGBA8, kCIFormatABGR8;
typedef NSString *CIImageOption NS_TYPED_ENUM;
FOUNDATION_EXPORT CIImageOption const kCIImageColorSpace, kCIImageProperties, kCIImageApplyOrientationProperty;

// A recipe: nothing is computed before a CIContext draws it. The y axis goes up.
@interface CIImage : NSObject <NSSecureCoding, NSCopying>
+ (CIImage *)imageWithCGImage:(CGImageRef)image;
+ (CIImage *)imageWithCGImage:(CGImageRef)image options:(nullable NSDictionary<CIImageOption, id> *)options;
+ (nullable CIImage *)imageWithData:(NSData *)data;
+ (nullable CIImage *)imageWithData:(NSData *)data options:(nullable NSDictionary<CIImageOption, id> *)options;
+ (nullable CIImage *)imageWithContentsOfURL:(NSURL *)url;
+ (nullable CIImage *)imageWithContentsOfURL:(NSURL *)url options:(nullable NSDictionary<CIImageOption, id> *)options;
+ (CIImage *)imageWithColor:(CIColor *)color;
+ (CIImage *)emptyImage;
- (instancetype)initWithCGImage:(CGImageRef)image;
- (instancetype)initWithCGImage:(CGImageRef)image options:(nullable NSDictionary<CIImageOption, id> *)options;
- (nullable instancetype)initWithData:(NSData *)data;
- (nullable instancetype)initWithData:(NSData *)data options:(nullable NSDictionary<CIImageOption, id> *)options;
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url;
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url options:(nullable NSDictionary<CIImageOption, id> *)options;
- (instancetype)initWithColor:(CIColor *)color;
- (CIImage *)imageByApplyingTransform:(CGAffineTransform)matrix;
- (CIImage *)imageByApplyingOrientation:(int)orientation;
- (CIImage *)imageByApplyingCGOrientation:(CGImagePropertyOrientation)orientation;
- (CGAffineTransform)imageTransformForOrientation:(int)orientation;
- (CIImage *)imageByCompositingOverImage:(CIImage *)destination;
- (CIImage *)imageByCroppingToRect:(CGRect)rect;
- (CIImage *)imageByClampingToExtent;
- (CIImage *)imageByClampingToRect:(CGRect)rect;
- (CIImage *)imageByApplyingFilter:(NSString *)name withInputParameters:(nullable NSDictionary<NSString *, id> *)parameters;
- (CIImage *)imageByApplyingFilter:(NSString *)name;
- (CIImage *)imageByApplyingGaussianBlurWithSigma:(double)sigma;
- (CIImage *)imageBySettingAlphaOneInExtent:(CGRect)extent;
@property (nonatomic, readonly) CGRect extent;
@property (atomic, readonly) NSDictionary<NSString *, id> *properties;
@property (atomic, readonly, nullable) NSURL *url;
@property (nonatomic, readonly, nullable) CGColorSpaceRef colorSpace;
@property (nonatomic, readonly, nullable) CGImageRef CGImage;
@end
NS_ASSUME_NONNULL_END
#endif
