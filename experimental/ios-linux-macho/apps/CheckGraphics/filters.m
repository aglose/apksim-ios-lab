// Core Image and vImage as image libraries use them: a CGImage in, a CGImage out.
#import "check.h"
#import <Accelerate/Accelerate.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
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

static NSData *written(CFStringRef type, NSArray *images, NSDictionary *common, NSDictionary *each) {
  NSMutableData *out = [NSMutableData data];
  CGImageDestinationRef d = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)out, type, images.count, NULL);
  CGImageDestinationSetProperties(d, (__bridge CFDictionaryRef)common);
  for (id image in images) CGImageDestinationAddImage(d, (__bridge CGImageRef)image, (__bridge CFDictionaryRef)each);
  bool ok = CGImageDestinationFinalize(d);
  CFRelease(d);
  return ok ? out : nil;
}

static void animations(CGImageRef halves) {
  UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
  format.scale = 1;
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 20) format:format];
  UIImage *many = [renderer imageWithActions:^(UIGraphicsImageRendererContext *c) {
    for (int i = 0; i < 800; i++) {
      [[UIColor colorWithRed:i % 40 / 39.0 green:i / 40 / 19.0 blue:0.5 alpha:1] setFill];
      [c fillRect:CGRectMake(i % 40, i / 40, 1, 1)];
    }
  }];
  UIImage *hole = [renderer imageWithActions:^(UIGraphicsImageRendererContext *c) {
    [UIColor.greenColor setFill];
    [c fillRect:CGRectMake(0, 0, 20, 20)];
  }];
  NSArray *frames = @[ (__bridge id)halves, (__bridge id)many.CGImage, (__bridge id)hole.CGImage ];
  for (int png = 0; png < 2; png++) {
    CFStringRef group = png ? kCGImagePropertyPNGDictionary : kCGImagePropertyGIFDictionary;
    NSString *key = (__bridge NSString *)group, *what = png ? @"APNG" : @"GIF";
    NSData *file = written(png ? CFSTR("public.png") : CFSTR("com.compuserve.gif"), frames, @{key : @{@"LoopCount" : @4}}, @{key : @{@"DelayTime" : @0.25}});
    CGImageSourceRef in = CGImageSourceCreateWithData((__bridge CFDataRef)file ?: (__bridge CFDataRef)[NSData data], NULL);
    CHECK(CGImageSourceGetCount(in) == 3, "written animation", "%s: %zu frames, %lu bytes", what.UTF8String, CGImageSourceGetCount(in), file.length);
    NSDictionary *common = CFBridgingRelease(CGImageSourceCopyProperties(in, NULL)), *own = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(in, 1, NULL));
    CHECK([common[key][@"LoopCount"] intValue] == 4 && fabs([own[key][@"UnclampedDelayTime"] doubleValue] - 0.25) < 1e-6, "its loops and delays", "%s", [NSString stringWithFormat:@"%@ %@", common, own].UTF8String);
    CGImageRef a = CGImageSourceCreateImageAtIndex(in, 0, NULL), b = CGImageSourceCreateImageAtIndex(in, 1, NULL), c = CGImageSourceCreateImageAtIndex(in, 2, NULL);
    PIXEL(pixel(a, 2, 2), 255, 0, 0, 255, 0, "frame 1, left");
    PIXEL(pixel(a, 38, 2), 0, 0, 255, 255, 0, "frame 1, right");
    PIXEL(pixel(b, 1, 18), 7, 242, 128, 255, png ? 1 : 16, "frame 2, of 800 colours");
    PIXEL(pixel(b, 38, 1), 248, 13, 128, 255, png ? 1 : 16, "frame 2, of 800 colours");
    PIXEL(pixel(c, 2, 2), 0, 255, 0, 255, 0, "frame 3, left");
    PIXEL(pixel(c, 38, 2), 0, 0, 0, 0, 0, "frame 3, nothing there");
    CGImageRelease(a), CGImageRelease(b), CGImageRelease(c);
    CFRelease(in);
  }

  CGContextRef noise = bitmap(64, 64);
  uint32_t seed = 1;
  for (int i = 0; i < 4096; i++) {
    seed = seed * 1103515245 + 12345;
    CGContextSetRGBFillColor(noise, i < 64 ? 1 : (seed >> 16 & 255) / 255.0, i < 64 ? 0 : (seed >> 8 & 255) / 255.0, i < 4032 ? 0 : 1, 1);
    CGContextFillRect(noise, CGRectMake(i % 64, 63 - i / 64, 1, 1));
  }
  CGImageRef noisy = CGBitmapContextCreateImage(noise);
  NSData *whole = UIImagePNGRepresentation([UIImage imageWithCGImage:noisy]);
  CGImageRelease(noisy);
  CGContextRelease(noise);
  CGImageSourceRef growing = CGImageSourceCreateIncremental(NULL);
  CGImageSourceUpdateData(growing, (__bridge CFDataRef)[whole subdataWithRange:NSMakeRange(0, 33)], false);
  NSDictionary *early = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(growing, 0, NULL));
  CHECK([early[@"PixelWidth"] intValue] == 64 && [early[@"PixelHeight"] intValue] == 64, "the size from the first bytes", "%s", early.description.UTF8String);
  CGImageSourceUpdateData(growing, (__bridge CFDataRef)[whole subdataWithRange:NSMakeRange(0, whole.length / 2)], false);
  CHECK(CGImageSourceGetStatus(growing) == kCGImageStatusIncomplete, "half a file", "status %d", CGImageSourceGetStatus(growing));
  CGImageRef half = CGImageSourceCreateImageAtIndex(growing, 0, NULL);
  CHECK(CGImageGetWidth(half) == 64 && CGImageGetHeight(half) == 64, "is a whole picture", "%zu x %zu", CGImageGetWidth(half), CGImageGetHeight(half));
  PIXEL(pixel(half, 38, 0), 255, 0, 0, 255, 0, "with what is there");
  PIXEL(pixel(half, 38, 63), 0, 0, 0, 0, 0, "and nothing below");
  CGImageRelease(half);
  CGImageSourceUpdateData(growing, (__bridge CFDataRef)whole, true);
  half = CGImageSourceCreateImageAtIndex(growing, 0, NULL);
  Px last = pixel(half, 38, 63);
  CHECK(last.b == 255 && last.a == 255, "until the rest comes", "%d %d", last.b, last.a);
  CHECK(CGImageSourceGetStatus(growing) == kCGImageStatusComplete, "all of the file", "status %d", CGImageSourceGetStatus(growing));
  CGImageRelease(half);
  CFRelease(growing);
}

void filters(void) {
  CGImageRef image = halves();
  core_image(image);
  v_image(image);
  animations(image);
  CGImageRelease(image);
  NSValue *box = @(CGRectMake(1, 2, 3, 4)), *insets = @(UIEdgeInsetsMake(1, 2, 3, 4));
  RECT(box.CGRectValue, 1, 2, 3, 4, 0, "a boxed rectangle");
  CHECK(insets.UIEdgeInsetsValue.right == 4 && [insets isEqual:[NSValue valueWithUIEdgeInsets:UIEdgeInsetsMake(1, 2, 3, 4)]], "boxed insets", "differ");
}
