// RTF (Microsoft's Rich Text Format Specification 1.9.1): text with fonts, sizes, weights, lines, colours, links and paragraphs.
#import <UIKit/NSAttributedString.h>
NSAttributedString *apx_rtf_read(NSData *data);  // nil: it is none
NSData *apx_rtf_write(NSAttributedString *text);
