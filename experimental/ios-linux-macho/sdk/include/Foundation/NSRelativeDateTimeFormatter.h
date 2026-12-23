#ifndef APX_NSRELATIVEDATETIMEFORMATTER_H
#define APX_NSRELATIVEDATETIMEFORMATTER_H
#include <Foundation/NSCalendar.h>
#include <Foundation/NSFormatter.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterStyle) {
  NSRelativeDateTimeFormatterStyleNumeric = 0,
  NSRelativeDateTimeFormatterStyleNamed,
};
typedef NS_ENUM(NSInteger, NSRelativeDateTimeFormatterUnitsStyle) {
  NSRelativeDateTimeFormatterUnitsStyleFull = 0,
  NSRelativeDateTimeFormatterUnitsStyleSpellOut,
  NSRelativeDateTimeFormatterUnitsStyleShort,
  NSRelativeDateTimeFormatterUnitsStyleAbbreviated,
};
@interface NSRelativeDateTimeFormatter : NSFormatter
@property NSRelativeDateTimeFormatterStyle dateTimeStyle;
@property NSRelativeDateTimeFormatterUnitsStyle unitsStyle;
@property NSFormattingContext formattingContext;
@property(null_resettable, copy) NSCalendar *calendar;
@property(null_resettable, copy) NSLocale *locale;
- (NSString *)localizedStringFromDateComponents:(NSDateComponents *)dateComponents;
- (NSString *)localizedStringFromTimeInterval:(NSTimeInterval)timeInterval;
- (NSString *)localizedStringForDate:(NSDate *)date relativeToDate:(NSDate *)referenceDate;
@end
@interface NSListFormatter : NSFormatter
@property(null_resettable, copy) NSLocale *locale;
@property(nullable, copy) NSFormatter *itemFormatter;
+ (NSString *)localizedStringByJoiningStrings:(NSArray<NSString *> *)strings;
- (nullable NSString *)stringFromItems:(NSArray *)items;
@end
NS_ASSUME_NONNULL_END
#endif
