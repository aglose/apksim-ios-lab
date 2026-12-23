#ifndef APX_NSTEXTCHECKINGRESULT_H
#define APX_NSTEXTCHECKINGRESULT_H
#include <Foundation/NSObject.h>
#include <Foundation/NSRange.h>
@class NSString, NSArray<ObjectType>, NSURL, NSRegularExpression, NSDate;
NS_ASSUME_NONNULL_BEGIN
typedef NS_OPTIONS(uint64_t, NSTextCheckingType) {
  NSTextCheckingTypeOrthography = 1ULL << 0,
  NSTextCheckingTypeSpelling = 1ULL << 1,
  NSTextCheckingTypeDate = 1ULL << 3,
  NSTextCheckingTypeAddress = 1ULL << 4,
  NSTextCheckingTypeLink = 1ULL << 5,
  NSTextCheckingTypeRegularExpression = 1ULL << 10,
  NSTextCheckingTypePhoneNumber = 1ULL << 11,
};
typedef uint64_t NSTextCheckingTypes;
@interface NSTextCheckingResult : NSObject <NSCopying>
@property(readonly) NSTextCheckingType resultType;
@property(readonly) NSRange range;
@property(readonly) NSUInteger numberOfRanges;
@property(nullable, readonly, copy) NSRegularExpression *regularExpression;
@property(nullable, readonly, copy) NSURL *URL;
@property(nullable, readonly, copy) NSString *phoneNumber;
@property(nullable, readonly, copy) NSDate *date;
- (NSRange)rangeAtIndex:(NSUInteger)idx;
- (NSRange)rangeWithName:(NSString *)name;
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)offset;
+ (NSTextCheckingResult *)regularExpressionCheckingResultWithRanges:(NSRangePointer)ranges
                                                              count:(NSUInteger)count
                                                  regularExpression:(NSRegularExpression *)regularExpression;
+ (NSTextCheckingResult *)linkCheckingResultWithRange:(NSRange)range URL:(NSURL *)url;
+ (NSTextCheckingResult *)phoneNumberCheckingResultWithRange:(NSRange)range phoneNumber:(NSString *)phoneNumber;
@end
NS_ASSUME_NONNULL_END
#endif
