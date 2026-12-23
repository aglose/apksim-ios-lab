#include <CoreGraphics/CGPDF.h>
#include "apx.h"

static CGPDFDocumentRef unread(void) {
  apx_gap("CGPDFDocument: PDF files are not read");
  return NULL;
}
CGPDFDocumentRef CGPDFDocumentCreateWithProvider(CGDataProviderRef provider) { return unread(); }
CGPDFDocumentRef CGPDFDocumentCreateWithURL(CFURLRef url) { return unread(); }
CGPDFDocumentRef CGPDFDocumentRetain(CGPDFDocumentRef d) { return d; }
void CGPDFDocumentRelease(CGPDFDocumentRef d) {}
size_t CGPDFDocumentGetNumberOfPages(CGPDFDocumentRef d) { return 0; }
CGPDFPageRef CGPDFDocumentGetPage(CGPDFDocumentRef d, size_t number) { return NULL; }
CGPDFPageRef CGPDFPageRetain(CGPDFPageRef p) { return p; }
void CGPDFPageRelease(CGPDFPageRef p) {}
size_t CGPDFPageGetPageNumber(CGPDFPageRef p) { return 0; }
CGRect CGPDFPageGetBoxRect(CGPDFPageRef p, CGPDFBox box) { return CGRectNull; }
int CGPDFPageGetRotationAngle(CGPDFPageRef p) { return 0; }
CGAffineTransform CGPDFPageGetDrawingTransform(CGPDFPageRef p, CGPDFBox box, CGRect rect, int rotate, bool keep) { return CGAffineTransformIdentity; }
void CGContextDrawPDFPage(CGContextRef c, CGPDFPageRef page) {}
