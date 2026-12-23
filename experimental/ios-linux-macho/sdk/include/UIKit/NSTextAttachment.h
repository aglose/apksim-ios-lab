#ifndef NSTEXTATTACHMENT_H
#define NSTEXTATTACHMENT_H
#import <UIKit/NSAttributedString.h>
#import <UIKit/UIImage.h>
#define NSAttachmentCharacter 0xFFFC
@class NSFileWrapper;
@interface NSTextAttachment : NSObject <NSSecureCoding>
- (instancetype)initWithData:(NSData *)contentData ofType:(NSString *)uti;
+ (NSTextAttachment *)textAttachmentWithImage:(UIImage *)image;
@property(copy, nonatomic) NSData *contents;
@property(copy, nonatomic) NSString *fileType;
@property(strong, nonatomic) UIImage *image;
// Origin relative to the baseline, y up; a zero rect means the image's own size, sitting on the baseline.
@property(nonatomic) CGRect bounds;
@property(nonatomic) CGFloat lineLayoutPadding;
@end
@interface NSAttributedString (NSAttributedStringAttachmentConveniences)
+ (NSAttributedString *)attributedStringWithAttachment:(NSTextAttachment *)attachment;
@end
#endif
