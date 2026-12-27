#ifndef CGPDF_H
#define CGPDF_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGContext.h>
#include <CoreGraphics/CGDataConsumer.h>
#include <CoreGraphics/CGDataProvider.h>
#include <CoreGraphics/CGGeometry.h>
// No PDF file is read: the functions that open one report a gap and give NULL, which apps take for a file they cannot open.
CG_BEGIN_AUDITED
CG_EXTERN const CFStringRef kCGPDFContextMediaBox;
CG_EXTERN const CFStringRef kCGPDFContextCropBox;
CG_EXTERN const CFStringRef kCGPDFContextTitle;
CG_EXTERN const CFStringRef kCGPDFContextAuthor;
CG_EXTERN const CFStringRef kCGPDFContextCreator;
CG_EXTERN const CFStringRef kCGPDFContextSubject;
CG_EXTERN const CFStringRef kCGPDFContextKeywords;
CG_EXTERN const CFStringRef kCGPDFContextUserPassword;
CG_EXTERN const CFStringRef kCGPDFContextOwnerPassword;
typedef struct CGPDFDocument *CGPDFDocumentRef;
typedef struct CGPDFPage *CGPDFPageRef;
typedef CF_ENUM(int32_t, CGPDFBox) { kCGPDFMediaBox, kCGPDFCropBox, kCGPDFBleedBox, kCGPDFTrimBox, kCGPDFArtBox };
CG_EXTERN CGPDFDocumentRef _Nullable CGPDFDocumentCreateWithProvider(CGDataProviderRef provider) CF_RETURNS_RETAINED;
CG_EXTERN CGPDFDocumentRef _Nullable CGPDFDocumentCreateWithURL(CFURLRef url) CF_RETURNS_RETAINED;
CG_EXTERN CGPDFDocumentRef _Nullable CGPDFDocumentRetain(CGPDFDocumentRef _Nullable document);
CG_EXTERN void CGPDFDocumentRelease(CGPDFDocumentRef _Nullable document);
CG_EXTERN size_t CGPDFDocumentGetNumberOfPages(CGPDFDocumentRef document) CF_SWIFT_NAME(getter:CGPDFDocument.numberOfPages(self:));
CG_EXTERN CGPDFPageRef _Nullable CGPDFDocumentGetPage(CGPDFDocumentRef document, size_t number);  // from 1
CG_EXTERN CGPDFPageRef _Nullable CGPDFPageRetain(CGPDFPageRef _Nullable page);
CG_EXTERN void CGPDFPageRelease(CGPDFPageRef _Nullable page);
CG_EXTERN size_t CGPDFPageGetPageNumber(CGPDFPageRef page) CF_SWIFT_NAME(getter:CGPDFPage.pageNumber(self:));
CG_EXTERN CGRect CGPDFPageGetBoxRect(CGPDFPageRef page, CGPDFBox box) CF_SWIFT_NAME(CGPDFPage.getBoxRect(self:_:));
CG_EXTERN int CGPDFPageGetRotationAngle(CGPDFPageRef page) CF_SWIFT_NAME(getter:CGPDFPage.rotationAngle(self:));
CG_EXTERN CGAffineTransform CGPDFPageGetDrawingTransform(CGPDFPageRef page, CGPDFBox box, CGRect rect, int rotate, bool preserveAspectRatio) CF_SWIFT_NAME(CGPDFPage.getDrawingTransform(self:_:rect:rotate:preserveAspectRatio:));
CG_EXTERN void CGContextDrawPDFPage(CGContextRef context, CGPDFPageRef page) CF_SWIFT_NAME(CGContext.drawPDFPage(self:_:));
// Writing one: every page is what is drawn between its begin and end.
CG_EXTERN CGContextRef _Nullable CGPDFContextCreate(CGDataConsumerRef consumer, const CGRect *_Nullable mediaBox,
                                          CFDictionaryRef _Nullable auxiliaryInfo) CF_RETURNS_RETAINED;
CG_EXTERN CGContextRef _Nullable CGPDFContextCreateWithURL(CFURLRef url, const CGRect *_Nullable mediaBox,
                                                 CFDictionaryRef _Nullable auxiliaryInfo) CF_RETURNS_RETAINED;
CG_EXTERN void CGPDFContextBeginPage(CGContextRef context, CFDictionaryRef _Nullable pageInfo);
CG_EXTERN void CGPDFContextEndPage(CGContextRef context);
CG_EXTERN void CGPDFContextClose(CGContextRef context);
CG_END_AUDITED
#endif
