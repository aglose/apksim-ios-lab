// PDF files that apps write, by cairo's PDF surface. Pages are drawn as into a bitmap: fonts, paths and images stay
// what they are where cairo can. APX_NO_ARC
#import "CGInternal.h"

const CFStringRef kCGPDFContextMediaBox = CFSTR("kCGPDFContextMediaBox");
const CFStringRef kCGPDFContextCropBox = CFSTR("kCGPDFContextCropBox");
const CFStringRef kCGPDFContextTitle = CFSTR("kCGPDFContextTitle");
const CFStringRef kCGPDFContextAuthor = CFSTR("kCGPDFContextAuthor");
const CFStringRef kCGPDFContextCreator = CFSTR("kCGPDFContextCreator");
const CFStringRef kCGPDFContextSubject = CFSTR("kCGPDFContextSubject");
const CFStringRef kCGPDFContextKeywords = CFSTR("kCGPDFContextKeywords");
const CFStringRef kCGPDFContextUserPassword = CFSTR("kCGPDFContextUserPassword");
const CFStringRef kCGPDFContextOwnerPassword = CFSTR("kCGPDFContextOwnerPassword");

@interface ApxCGPDF : NSObject {
 @public
  CGDataConsumerRef consumer;
  cairo_surface_t *surface;
  CGRect box;
  bool open, page;
  ApxGState *outer;  // of the document, below that of the open page
}
@end
static void close_pdf(ApxCGPDF *p) {
  if (!p->open) return;
  p->open = false;
  cairo_surface_finish(p->surface);  // the last bytes go to the consumer
  CGDataConsumerRelease(p->consumer);  // which writes a file when it goes: apps read it before they release the context
  p->consumer = NULL;
}
@implementation ApxCGPDF
- (void)dealloc {
  close_pdf(self);
  cairo_surface_destroy(surface);
  [super dealloc];
}
@end

static int put(void *consumer, const unsigned char *data, unsigned length) {
  ApxCGDataConsumerPut(consumer, data, length);
  return 0;
}
static ApxCGPDF *pdf_of(CGContextRef c) { return c ? ((ApxCGContext *)c)->pdf : nil; }

CGContextRef CGPDFContextCreate(CGDataConsumerRef consumer, const CGRect *box, CFDictionaryRef info) {
  if (!consumer) return NULL;
  ApxCGPDF *p = [[ApxCGPDF alloc] init];
  p->consumer = CGDataConsumerRetain(consumer);
  p->box = box ? CGRectStandardize(*box) : CGRectMake(0, 0, 612, 792);  // US Letter
  p->surface = cairo_pdf_surface_create_for_stream(put, consumer, p->box.size.width, p->box.size.height);
  cairo_pdf_surface_restrict_to_version(p->surface, 0);  // 1.4, which every reader knows
  p->open = true;
  struct {
    CFStringRef key;
    int what;
  } texts[] = {{kCGPDFContextTitle, 0}, {kCGPDFContextAuthor, 1}, {kCGPDFContextSubject, 2}, {kCGPDFContextCreator, 4}};
  for (int i = 0; i < 4; i++) {
    NSString *s = [(NSDictionary *)info objectForKey:(id)texts[i].key];
    if ([s isKindOfClass:[NSString class]]) cairo_pdf_surface_set_metadata(p->surface, texts[i].what, [s UTF8String]);
  }
  if ([(NSDictionary *)info objectForKey:(id)kCGPDFContextUserPassword])
    apx_gap("CGPDFContextCreate: the file has no password");
  ApxCGContext *c = [[ApxCGContext alloc] init];
  c->pdf = p;
  cairo_matrix_init(&c->base, 1, 0, 0, -1, -p->box.origin.x, p->box.origin.y + p->box.size.height);
  cairo_t *cr = cairo_create(p->surface);
  cairo_save(cr);
  ApxCGContextInit(c, cr);
  return (CGContextRef)c;
}
CGContextRef CGPDFContextCreateWithURL(CFURLRef url, const CGRect *box, CFDictionaryRef info) {
  CGDataConsumerRef d = CGDataConsumerCreateWithURL(url);
  CGContextRef c = CGPDFContextCreate(d, box, info);
  CGDataConsumerRelease(d);
  return c;
}
void CGPDFContextBeginPage(CGContextRef ref, CFDictionaryRef info) {
  ApxCGPDF *p = pdf_of(ref);
  if (!p || !p->open) return;
  if (p->page) CGPDFContextEndPage(ref);
  CGRect box = p->box;
  NSData *own = [(NSDictionary *)info objectForKey:(id)kCGPDFContextMediaBox];
  if ([own isKindOfClass:[NSData class]] && [own length] == sizeof box) [own getBytes:&box length:sizeof box];
  box = CGRectStandardize(box);
  cairo_pdf_surface_set_size(p->surface, box.size.width, box.size.height);
  // Every page counts from the bottom left of its own box, and begins with a new graphics state.
  ApxCGContext *c = (ApxCGContext *)ref;
  p->outer = c->g;
  CGContextSaveGState(ref);
  cairo_matrix_init(&c->base, 1, 0, 0, -1, -box.origin.x, CGRectGetMaxY(box));
  CGContextConcatCTM(ref, CGAffineTransformIdentity);  // for cairo's matrix
  p->page = true;
}
void CGPDFContextEndPage(CGContextRef ref) {
  ApxCGPDF *p = pdf_of(ref);
  if (!p || !p->page) return;
  p->page = false;
  ApxCGContext *c = (ApxCGContext *)ref;
  while (c->g != p->outer && c->g->next) CGContextRestoreGState(ref);  // also what the page has left on the stack
  cairo_show_page(c->cr);
}
void CGContextBeginPage(CGContextRef c, const CGRect *box) {
  NSData *own = box ? [NSData dataWithBytes:box length:sizeof *box] : nil;
  CGPDFContextBeginPage(
      c, own ? (CFDictionaryRef)[NSDictionary dictionaryWithObject:own forKey:(id)kCGPDFContextMediaBox] : NULL);
}
void CGContextEndPage(CGContextRef c) { CGPDFContextEndPage(c); }
void CGPDFContextClose(CGContextRef ref) {
  ApxCGPDF *p = pdf_of(ref);
  if (!p) return;
  CGPDFContextEndPage(ref);
  close_pdf(p);
}
