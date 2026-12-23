#ifndef APX_NSTEXTCHECKINGRESULT_H
#define APX_NSTEXTCHECKINGRESULT_H
#include <Foundation/NSObject.h>
#include <Foundation/NSRange.h>
@class NSString, NSArray<ObjectType>, NSURL, NSRegularExpression, NSDate, NSTimeZone,
    NSDictionary<KeyType, ObjectType>;
NS_ASSUME_NONNULL_BEGIN
typedef NS_OPTIONS(uint64_t, NSTextCheckingType) {
  NSTextCheckingTypeOrthography = 1ULL << 0,
  NSTextCheckingTypeSpelling = 1ULL << 1,
  NSTextCheckingTypeDate = 1ULL << 3,
  NSTextCheckingTypeAddress = 1ULL << 4,
  NSTextCheckingTypeLink = 1ULL << 5,
  NSTextCheckingTypeRegularExpression = 1ULL << 10,
  NSTextCheckingTypePhoneNumber = 1ULL << 11,
  NSTextCheckingTypeTransitInformation = 1ULL << 12
};
enum { NSTextCheckingAllTypes = 0xffffffffffffffffULL };
typedef NSString *NSTextCheckingKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingNameKey, NSTextCheckingJobTitleKey,
    NSTextCheckingOrganizationKey, NSTextCheckingStreetKey, NSTextCheckingCityKey, NSTextCheckingStateKey,
    NSTextCheckingZIPKey, NSTextCheckingCountryKey, NSTextCheckingPhoneKey, NSTextCheckingAirlineKey,
    NSTextCheckingFlightKey;
typedef uint64_t NSTextCheckingTypes;
@interface NSTextCheckingResult : NSObject <NSCopying, NSSecureCoding>
@property(readonly) NSTextCheckingType resultType;
@property(readonly) NSRange range;
@property(readonly) NSUInteger numberOfRanges;
@property(nullable, readonly, copy) NSRegularExpression *regularExpression;
@property(nullable, readonly, copy) NSURL *URL;
@property(nullable, readonly, copy) NSString *phoneNumber;
@property(nullable, readonly, copy) NSDate *date;
@property(nullable, readonly, copy) NSTimeZone *timeZone;
@property(readonly) double duration;
@property(nullable, readonly, copy) NSDictionary<NSTextCheckingKey, NSString *> *components;
@property(nullable, readonly, copy) NSDictionary<NSTextCheckingKey, NSString *> *addressComponents;
- (NSRange)rangeAtIndex:(NSUInteger)idx;
- (NSRange)rangeWithName:(NSString *)name;
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)offset;
+ (NSTextCheckingResult *)regularExpressionCheckingResultWithRanges:(NSRangePointer)ranges
                                                              count:(NSUInteger)count
                                                  regularExpression:(NSRegularExpression *)regularExpression;
+ (NSTextCheckingResult *)linkCheckingResultWithRange:(NSRange)range URL:(NSURL *)url;
+ (NSTextCheckingResult *)phoneNumberCheckingResultWithRange:(NSRange)range phoneNumber:(NSString *)phoneNumber;
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range date:(NSDate *)date;
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range
                                                 date:(NSDate *)date
                                             timeZone:(NSTimeZone *)timeZone
                                             duration:(double)duration;
+ (NSTextCheckingResult *)addressCheckingResultWithRange:(NSRange)range
                                              components:(NSDictionary<NSTextCheckingKey, NSString *> *)components;
+ (NSTextCheckingResult *)transitInformationCheckingResultWithRange:(NSRange)range
                                                         components:
                                                             (NSDictionary<NSTextCheckingKey, NSString *> *)components;
@end
NS_ASSUME_NONNULL_END
#endif
