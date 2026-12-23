#ifndef CATEXTLAYER_H
#define CATEXTLAYER_H
#import <QuartzCore/CALayer.h>
typedef NSString *CATextLayerTruncationMode NS_TYPED_ENUM;
typedef NSString *CATextLayerAlignmentMode NS_TYPED_ENUM;
@interface CATextLayer : CALayer
@property(copy) id string;
@property CFTypeRef font;
@property CGFloat fontSize;
@property CGColorRef foregroundColor;
@property(getter=isWrapped) BOOL wrapped;
@property(copy) CATextLayerTruncationMode truncationMode;
@property(copy) CATextLayerAlignmentMode alignmentMode;
@property BOOL allowsFontSubpixelQuantization;
@end
CA_EXTERN CATextLayerTruncationMode const kCATruncationNone, kCATruncationStart, kCATruncationEnd, kCATruncationMiddle;
CA_EXTERN CATextLayerAlignmentMode const kCAAlignmentNatural, kCAAlignmentLeft, kCAAlignmentRight, kCAAlignmentCenter,
    kCAAlignmentJustified;
#endif
