#ifndef APX_CICONTEXT_H
#define APX_CICONTEXT_H
#import <CoreImage/CIImage.h>
NS_ASSUME_NONNULL_BEGIN
typedef NSString *CIContextOption NS_TYPED_ENUM;
FOUNDATION_EXPORT CIContextOption const kCIContextOutputColorSpace, kCIContextWorkingColorSpace, kCIContextWorkingFormat,
    kCIContextHighQualityDownsample, kCIContextCacheIntermediates, kCIContextUseSoftwareRenderer, kCIContextPriorityRequestLow, kCIContextName;
@interface CIContext : NSObject
+ (CIContext *)context;
+ (CIContext *)contextWithOptions:(nullable NSDictionary<CIContextOption, id> *)options;
+ (CIContext *)contextWithCGContext:(CGContextRef)context options:(nullable NSDictionary<CIContextOption, id> *)options;
- (instancetype)init;
- (instancetype)initWithOptions:(nullable NSDictionary<CIContextOption, id> *)options;
@property (nullable, nonatomic, readonly) CGColorSpaceRef workingColorSpace;
@property (nonatomic, readonly) CIFormat workingFormat;
- (void)drawImage:(CIImage *)image inRect:(CGRect)inRect fromRect:(CGRect)fromRect;
- (void)render:(CIImage *)image toBitmap:(void *)data rowBytes:(ptrdiff_t)rowBytes bounds:(CGRect)bounds format:(CIFormat)format
    colorSpace:(nullable CGColorSpaceRef)colorSpace;
- (nullable CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)fromRect CF_RETURNS_RETAINED;
- (nullable CGImageRef)createCGImage:(CIImage *)image fromRect:(CGRect)fromRect format:(CIFormat)format
                          colorSpace:(nullable CGColorSpaceRef)colorSpace CF_RETURNS_RETAINED;
- (CGSize)inputImageMaximumSize;
- (CGSize)outputImageMaximumSize;
- (void)clearCaches;
@end
NS_ASSUME_NONNULL_END
#endif
