#ifndef CGPDF_H
#define CGPDF_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGContext.h>
#include <CoreGraphics/CGDataConsumer.h>
#include <CoreGraphics/CGDataProvider.h>
#include <CoreGraphics/CGGeometry.h>
// No PDF file is read: the functions that open one report a gap and give NULL, which apps take for a file they cannot open.
CG_EXTERN const CFStringRef kCGPDFContextMediaBox;
CG_EXTERN const CFStringRef kCGPDFContextCropBox;
CG_EXTERN const CFStringRef kCGPDFContextTitle;
CG_EXTERN const CFStringRef kCGPDFContextAuthor;
CG_EXTERN const CFStringRef kCGPDFContextCreator;
CG_EXTERN const CFStringRef kCGPDFContextSubject;
CG_EXTERN const CFStringRef kCGPDFContextKeywords;
CG_EXTERN const CFStringRef kCGPDFContextUserPassword;
CG_EXTERN const CFStringRef kCGPDFContextOwnerPassword;
CG_BEGIN_AUDITED
typedef struct CGPDFDocument *CGPDFDocumentRef;
typedef struct CGPDFPage *CGPDFPageRef;
typedef enum CGPDFBox : int32_t { kCGPDFMediaBox, kCGPDFCropBox, kCGPDFBleedBox, kCGPDFTrimBox, kCGPDFArtBox } CGPDFBox;
CG_EXTERN CGPDFDocumentRef CGPDFDocumentCreateWithProvider(CGDataProviderRef provider) CF_RETURNS_RETAINED;
CG_EXTERN CGPDFDocumentRef CGPDFDocumentCreateWithURL(CFURLRef url) CF_RETURNS_RETAINED;
CG_EXTERN CGPDFDocumentRef CGPDFDocumentRetain(CGPDFDocumentRef document);
CG_EXTERN void CGPDFDocumentRelease(CGPDFDocumentRef document);
CG_EXTERN size_t CGPDFDocumentGetNumberOfPages(CGPDFDocumentRef document);
CG_EXTERN CGPDFPageRef CGPDFDocumentGetPage(CGPDFDocumentRef document, size_t number);  // from 1
CG_EXTERN CGPDFPageRef CGPDFPageRetain(CGPDFPageRef page);
CG_EXTERN void CGPDFPageRelease(CGPDFPageRef page);
CG_EXTERN size_t CGPDFPageGetPageNumber(CGPDFPageRef page);
CG_EXTERN CGRect CGPDFPageGetBoxRect(CGPDFPageRef page, CGPDFBox box);
CG_EXTERN int CGPDFPageGetRotationAngle(CGPDFPageRef page);
CG_EXTERN CGAffineTransform CGPDFPageGetDrawingTransform(CGPDFPageRef page, CGPDFBox box, CGRect rect, int rotate, bool preserveAspectRatio);
CG_EXTERN void CGContextDrawPDFPage(CGContextRef context, CGPDFPageRef page);
// Writing one: every page is what is drawn between its begin and end.
CG_EXTERN CGContextRef CGPDFContextCreate(CGDataConsumerRef consumer, const CGRect *mediaBox,
                                          CFDictionaryRef auxiliaryInfo) CF_RETURNS_RETAINED;
CG_EXTERN CGContextRef CGPDFContextCreateWithURL(CFURLRef url, const CGRect *mediaBox,
                                                 CFDictionaryRef auxiliaryInfo) CF_RETURNS_RETAINED;
CG_EXTERN void CGPDFContextBeginPage(CGContextRef context, CFDictionaryRef pageInfo);
CG_EXTERN void CGPDFContextEndPage(CGContextRef context);
CG_EXTERN void CGPDFContextClose(CGContextRef context);
CG_END_AUDITED
#endif
