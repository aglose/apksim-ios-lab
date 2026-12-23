// Core Image and vImage as image libraries use them: a CGImage in, a CGImage out.
#import "check.h"
#import <Accelerate/Accelerate.h>
#import <CoreImage/CoreImage.h>
#import <UIKit/UIKit.h>

static CGImageRef halves(void) CF_RETURNS_RETAINED;  // 40 x 20: red on the left, blue on the right, the lower half white
static CGImageRef halves(void) {
  CGContextRef c = bitmap(40, 20);
  CGContextSetRGBFillColor(c, 1, 0, 0, 1);
  CGContextFillRect(c, CGRectMake(0, 10, 20, 10));
  CGContextSetRGBFillColor(c, 0, 0, 1, 1);
  CGContextFillRect(c, CGRectMake(20, 10, 20, 10));
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(0, 0, 40, 10));
  CGImageRef i = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  return i;
}

static void core_image(CGImageRef image) {
  CIContext *context = [CIContext contextWithOptions:nil];
  CIImage *in = [CIImage imageWithCGImage:image];
  RECT(in.extent, 0, 0, 40, 20, 0, "the extent of an image");
  CGImageRef out = [context createCGImage:in fromRect:in.extent];
  PIXEL(pixel(out, 2, 2), 255, 0, 0, 255, 1, "nothing done to it, left");
  PIXEL(pixel(out, 38, 2), 0, 0, 255, 255, 1, "nothing done to it, right");
  PIXEL(pixel(out, 2, 18), 255, 255, 255, 255, 1, "nothing done to it, below");
  CGImageRelease(out);
  CIFilter *f = [CIFilter filterWithName:@"CIColorInvert"];
  [f setValue:in forKey:kCIInputImageKey];
  out = [context createCGImage:f.outputImage fromRect:in.extent];
  PIXEL(pixel(out, 2, 2), 0, 255, 255, 255, 1, "inverted");
  CGImageRelease(out);
  out = [context createCGImage:[in imageByCroppingToRect:CGRectMake(20, 10, 20, 10)] fromRect:CGRectMake(20, 10, 20, 10)];
  CHECK(CGImageGetWidth(out) == 20 && CGImageGetHeight(out) == 10, "cropped", "%zu x %zu", CGImageGetWidth(out), CGImageGetHeight(out));
  PIXEL(pixel(out, 1, 1), 0, 0, 255, 255, 1, "y counts from below");
  CGImageRelease(out);
  CIImage *blurred = [[in imageByClampingToExtent] imageByApplyingFilter:@"CIGaussianBlur" withInputParameters:@{kCIInputRadiusKey : @6}];
  out = [context createCGImage:blurred fromRect:in.extent];
  Px p = pixel(out, 20, 0);
  CHECK(p.r > 60 && p.b > 60 && p.a == 255 && abs(p.r - p.b) < 25, "blurred", "%d %d %d %d", p.r, p.g, p.b, p.a);
  CGImageRelease(out);
  CIImage *over = [[CIImage imageWithColor:[CIColor colorWithRed:0 green:1 blue:0 alpha:1]] imageByCroppingToRect:CGRectMake(0, 0, 10, 20)];
  out = [context createCGImage:[over imageByCompositingOverImage:in] fromRect:in.extent];
  PIXEL(pixel(out, 2, 2), 0, 255, 0, 255, 1, "composited, above");
  PIXEL(pixel(out, 12, 2), 255, 0, 0, 255, 1, "composited, beside");
  CGImageRelease(out);
  UIImage *made = [UIImage imageWithCIImage:f.outputImage scale:2 orientation:UIImageOrientationUp];
  CHECK(!made.CGImage && made.CIImage && made.size.width == 20 && made.size.height == 10, "an image of a CIImage", "%g x %g", made.size.width, made.size.height);
  UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:made.size] imageWithActions:^(UIGraphicsImageRendererContext *c) { [made drawAtPoint:CGPointZero]; }];
  PIXEL(pixel(drawn.CGImage, 2, 2), 0, 255, 255, 255, 2, "and drawn");
}

static void v_image(CGImageRef image) {
  vImage_CGImageFormat rgba = {.bitsPerComponent = 8, .bitsPerPixel = 32, .bitmapInfo = kCGBitmapByteOrderDefault | kCGImageAlphaPremultipliedLast};
  vImage_Buffer in, out;
  CHECK(vImageBuffer_InitWithCGImage(&in, &rgba, NULL, image, kvImageNoFlags) == kvImageNoError, "a buffer of an image", "refused");
  CHECK(in.width == 40 && in.height == 20 && in.rowBytes >= 160, "its size", "%lu x %lu", in.width, in.height);
  CHECK(vImageBuffer_Init(&out, 10, 20, 32, kvImageNoFlags) == kvImageNoError, "a buffer", "refused");
  CHECK(vImageScale_ARGB8888(&in, &out, NULL, kvImageHighQualityResampling) == kvImageNoError, "scaling", "refused");
  vImage_Error error = 1;
  CGImageRef small = vImageCreateCGImageFromBuffer(&out, &rgba, NULL, NULL, kvImageNoFlags, &error);
  CHECK(!error && CGImageGetWidth(small) == 20 && CGImageGetHeight(small) == 10, "an image of a buffer", "error %ld", error);
  PIXEL(pixel(small, 1, 1), 255, 0, 0, 255, 2, "scaled, left");
  PIXEL(pixel(small, 18, 1), 0, 0, 255, 255, 2, "scaled, right");
  PIXEL(pixel(small, 10, 8), 255, 255, 255, 255, 2, "scaled, below");
  CGImageRelease(small);
  free(in.data), free(out.data);
}

void filters(void) {
  CGImageRef image = halves();
  core_image(image);
  v_image(image);
  CGImageRelease(image);
  NSValue *box = @(CGRectMake(1, 2, 3, 4)), *insets = @(UIEdgeInsetsMake(1, 2, 3, 4));
  RECT(box.CGRectValue, 1, 2, 3, 4, 0, "a boxed rectangle");
  CHECK(insets.UIEdgeInsetsValue.right == 4 && [insets isEqual:[NSValue valueWithUIEdgeInsets:UIEdgeInsetsMake(1, 2, 3, 4)]], "boxed insets", "differ");
}
