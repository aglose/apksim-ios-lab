// Filters with typed properties (Swift: import CoreImage.CIFilterBuiltins). Only the ones here so far: the others are asked for by name.
#ifndef APX_CIFILTERBUILTINS_H
#define APX_CIFILTERBUILTINS_H
#import <CoreImage/CIBarcodeDescriptor.h>
#import <CoreImage/CIFilter.h>
NS_ASSUME_NONNULL_BEGIN
NS_SWIFT_NAME(CIFilterProtocol)
@protocol CIFilter
@property (readonly, nonatomic, nullable) CIImage *outputImage;
@end
@protocol CIQRCodeGenerator <CIFilter>
@property (nonatomic, retain) NSData *message;
@property (nonatomic, retain) NSString *correctionLevel;
@end
@protocol CIBarcodeGenerator <CIFilter>
@property (nonatomic, retain) CIBarcodeDescriptor *barcodeDescriptor;
@end
@interface CIFilter (Builtins)
+ (CIFilter<CIQRCodeGenerator> *)QRCodeGenerator NS_SWIFT_NAME(qrCodeGenerator());
+ (CIFilter<CIBarcodeGenerator> *)barcodeGeneratorFilter NS_SWIFT_NAME(barcodeGenerator());
@end
NS_ASSUME_NONNULL_END
#endif
