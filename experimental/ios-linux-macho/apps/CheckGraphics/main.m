// Core Graphics, colours, fonts, text and images, checked by the pixels and numbers they give. Prints FAIL lines and exits
// with 1 when something is off.
#import "check.h"
#include <stdlib.h>
int failures, checks;

CGContextRef bitmap(size_t w, size_t h) {
  CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
  CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, rgb, kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(rgb);
  return c;
}
static Px straight(const uint8_t *p) {
  int a = p[3];
  return a ? (Px){(p[0] * 255 + a / 2) / a, (p[1] * 255 + a / 2) / a, (p[2] * 255 + a / 2) / a, a} : (Px){0, 0, 0, 0};
}
Px at(CGContextRef c, int x, int y) {
  return straight((const uint8_t *)CGBitmapContextGetData(c) + y * CGBitmapContextGetBytesPerRow(c) + x * 4);
}
Px pixel(CGImageRef image, int x, int y) {
  if (!image) return (Px){-1, -1, -1, -1};
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGContextRef c = bitmap(w, h);
  CGContextDrawImage(c, CGRectMake(0, 0, w, h), image);
  Px p = at(c, x, y);
  CGContextRelease(c);
  return p;
}

int main(int argc, char **argv) {
  @autoreleasepool {
    core_graphics();
    colors_and_fonts();
    text();
    core_text();
    images();
  }
  printf("%s CheckGraphics: %d checks, %d failed\n", failures ? "FAIL" : "PASS", checks, failures);
  exit(failures ? 1 : 0);
}
