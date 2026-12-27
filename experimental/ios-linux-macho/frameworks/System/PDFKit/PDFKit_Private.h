// PDFKit over the PDF files of CoreGraphics (CGPDFInternal.h): documents and pages that can be changed, annotations and the view.
#ifndef PDFKIT_PRIVATE_H
#define PDFKIT_PRIVATE_H
#import <PDFKit/PDFKit.h>
#import "../../CoreGraphics/CGPDFInternal.h"

// The text of a page and where each UTF-16 unit of it is, in page space
@interface ApxPDFLayout : NSObject
- (instancetype)initWithPage:(CGPDFPageRef)page;
@property(nonatomic, readonly) NSString *string;
@property(nonatomic, readonly) NSArray<NSValue *> *lines;  // ranges, without the line feeds between them
- (CGRect)boundsAt:(NSUInteger)i;
- (CGRect)boundsOf:(NSRange)range;
- (CGFloat)sizeAt:(NSUInteger)i;
- (NSRange)lineAt:(NSUInteger)i;
- (NSUInteger)placeNear:(CGPoint)p;  // between which units a point is: 0 ... length
- (NSInteger)indexAt:(CGPoint)p;     // -1 if there is nothing
@end

@interface PDFDocument (Apx)
- (ApxCGPDFDocument *)_apxFile;
- (PDFPage *)_apxPageOf:(PDFDict *)dict;
- (PDFPage *)_apxMadePageOf:(PDFDict *)dict;  // nil where nobody asked for it yet
@end
@interface PDFPage (Apx)
- (void)_apxAttach:(CGPDFPageRef)ref to:(PDFDocument *)document;  // `ref` NULL: only another document
- (ApxPDFLayout *)_apxLayout;
- (PDFDict *)_apxDict;
- (CGSize)_apxSizeForBox:(PDFDisplayBox)box;  // as it is shown
- (NSArray<PDFAnnotation *> *)_apxLoadedAnnotations;  // nil if they are as in the file
- (NSDictionary<NSString *, NSValue *> *)_apxBoxes;
- (UIImage *)_apxImage;
- (void)_apxDrawPlain:(CGContextRef)c;  // in page space, without annotations
@end
@interface PDFSelection (Apx)
- (void)_apxAdd:(NSRange)range on:(PDFPage *)page;
- (NSIndexSet *)_apxOn:(PDFPage *)page;
- (BOOL)_apxIsEmpty;
@end
@interface PDFOutline (Apx)
- (instancetype)_apxInitWith:(PDFDict *)dict document:(PDFDocument *)document depth:(int)depth left:(int *)left __attribute__((objc_method_family(init)));
- (void)_apxSetDocument:(PDFDocument *)document;
@end
@interface PDFDestination (Apx)
+ (PDFDestination *)_apxFrom:(const PDFObject *)o document:(PDFDocument *)document;
- (NSArray *)_apxValueWithPages:(NSMapTable *)numbers;  // nil if its page is not in the file
@end
@interface PDFAction (Apx)
+ (PDFAction *)_apxFrom:(PDFDict *)dict document:(PDFDocument *)document;
- (NSDictionary *)_apxValueWithPages:(NSMapTable *)numbers;
@end
@interface PDFAnnotation (Apx)
- (void)_apxLoad:(PDFDict *)dict document:(PDFDocument *)document page:(PDFPage *)page;
- (BOOL)_apxNeedsLook;  // the file has none for it, or one of how it was
- (void)_apxTouch;      // its look is another now
- (NSDictionary *)_apxOwnValues;    // for a file, keys without a slash, and without what leads to other objects
- (NSDictionary *)_apxFieldValues;  // the same of a widget's field, which several can have in common
- (NSInteger)_apxFieldFlags;
- (NSString *)_apxState;                               // of a button: what the file calls how it is shown
- (void)_apxDraw:(CGContextRef)c;                      // in page space, by its properties
- (NSString *)_apxShownValue;                          // of a text or a choice
- (void)_apxReset;                                     // to its default value
@end
@interface PDFBorder (Apx)
- (void)_apxSetOf:(PDFAnnotation *)annotation;
- (void)_apxDrawIn:(CGRect)rect path:(CGPathRef)path context:(CGContextRef)c;  // `path`: another shape than the rectangle
@end
@interface PDFAppearanceCharacteristics (Apx)
- (void)_apxSetOf:(PDFAnnotation *)annotation;
@end

NSString *ApxPDFString(const PDFObject *o);       // nil if it is no string
NSString *ApxPDFSlashed(const PDFObject *o);      // of a name, "/Name"
NSString *ApxPDFWithSlash(NSString *name);
id ApxPDFValue(const PDFObject *o, int depth);    // as Foundation has it: names with their slash
UIColor *ApxPDFColor(id numbers);                 // of an array of 1, 3 or 4, or a color; nil if it is neither
CGRect ApxPDFInset(CGRect r, CGFloat by);           // empty where nothing is left
NSArray *ApxPDFNumbersOf(UIColor *color);
NSArray *ApxPDFRectValue(CGRect r);
void ApxPDFUpright(CGContextRef c, CGRect r, void (^draw)(CGRect r));  // `r` of page space, drawn in with UIKit from its upper left corner at 0, 0
NSData *ApxPDFDocumentData(PDFDocument *document, NSArray<PDFPage *> *pages, NSDictionary *options);
#endif
