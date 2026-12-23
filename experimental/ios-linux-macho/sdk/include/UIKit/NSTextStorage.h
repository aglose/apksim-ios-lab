// TextKit 1, as far as UITextView's own objects need it: custom layout managers are a gap.
#ifndef APX_NSTEXTSTORAGE_H
#define APX_NSTEXTSTORAGE_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/NSParagraphStyle.h>
@class NSLayoutManager, NSTextStorage;
@interface NSTextContainer : NSObject
- (instancetype)initWithSize:(CGSize)size;
@property (nonatomic) CGSize size;
@property (nonatomic, copy) NSArray *exclusionPaths;
@property (nonatomic) NSLineBreakMode lineBreakMode;
@property (nonatomic) CGFloat lineFragmentPadding;
@property (nonatomic) NSUInteger maximumNumberOfLines;
@property (nonatomic) BOOL widthTracksTextView, heightTracksTextView;
@property (nonatomic, assign) NSLayoutManager *layoutManager;
@end
@interface NSLayoutManager : NSObject
@property (nonatomic, assign) NSTextStorage *textStorage;
@property (nonatomic, readonly) NSArray<NSTextContainer *> *textContainers;
- (void)addTextContainer:(NSTextContainer *)container;
@property (nonatomic, readonly) NSUInteger numberOfGlyphs;
@property (nonatomic) BOOL allowsNonContiguousLayout;
- (void)ensureLayoutForTextContainer:(NSTextContainer *)container;
- (CGRect)usedRectForTextContainer:(NSTextContainer *)container;
- (NSRange)glyphRangeForTextContainer:(NSTextContainer *)container;
- (NSRange)glyphRangeForCharacterRange:(NSRange)charRange actualCharacterRange:(NSRangePointer)actualCharRange;
- (NSRange)characterRangeForGlyphRange:(NSRange)glyphRange actualGlyphRange:(NSRangePointer)actualGlyphRange;
- (CGRect)boundingRectForGlyphRange:(NSRange)glyphRange inTextContainer:(NSTextContainer *)container;
- (NSUInteger)characterIndexForPoint:(CGPoint)point inTextContainer:(NSTextContainer *)container
    fractionOfDistanceBetweenInsertionPoints:(CGFloat *)partialFraction;
- (void)drawGlyphsForGlyphRange:(NSRange)glyphsToShow atPoint:(CGPoint)origin;
@end
typedef NS_OPTIONS(NSUInteger, NSTextStorageEditActions) {
  NSTextStorageEditedAttributes = 1 << 0, NSTextStorageEditedCharacters = 1 << 1,
};
@protocol NSTextStorageDelegate <NSObject>
@optional
- (void)textStorage:(NSTextStorage *)textStorage didProcessEditing:(NSTextStorageEditActions)editedMask
              range:(NSRange)editedRange changeInLength:(NSInteger)delta;
@end
@interface NSTextStorage : NSMutableAttributedString
@property (nonatomic, readonly, copy) NSArray<NSLayoutManager *> *layoutManagers;
- (void)addLayoutManager:(NSLayoutManager *)aLayoutManager;
- (void)removeLayoutManager:(NSLayoutManager *)aLayoutManager;
@property (nonatomic, readonly) NSTextStorageEditActions editedMask;
@property (nonatomic, readonly) NSRange editedRange;
@property (nonatomic, readonly) NSInteger changeInLength;
@property (nonatomic, weak) id<NSTextStorageDelegate> delegate;
- (void)edited:(NSTextStorageEditActions)editedMask range:(NSRange)editedRange changeInLength:(NSInteger)delta;
- (void)processEditing;
@end
#endif
