#ifndef APX_NSNUMBERFORMATTER_H
#define APX_NSNUMBERFORMATTER_H
#include <Foundation/NSDecimalNumber.h>
#include <Foundation/NSFormatter.h>
#include <Foundation/NSLocale.h>
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, NSNumberFormatterStyle) {
  NSNumberFormatterNoStyle = 0,
  NSNumberFormatterDecimalStyle = 1,
  NSNumberFormatterCurrencyStyle = 2,
  NSNumberFormatterPercentStyle = 3,
  NSNumberFormatterScientificStyle = 4,
  NSNumberFormatterSpellOutStyle = 5,
  NSNumberFormatterOrdinalStyle = 6,
  NSNumberFormatterCurrencyISOCodeStyle = 8,
  NSNumberFormatterCurrencyPluralStyle = 9,
  NSNumberFormatterCurrencyAccountingStyle = 10,
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterPadPosition) {
  NSNumberFormatterPadBeforePrefix,
  NSNumberFormatterPadAfterPrefix,
  NSNumberFormatterPadBeforeSuffix,
  NSNumberFormatterPadAfterSuffix
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterRoundingMode) {
  NSNumberFormatterRoundCeiling,
  NSNumberFormatterRoundFloor,
  NSNumberFormatterRoundDown,
  NSNumberFormatterRoundUp,
  NSNumberFormatterRoundHalfEven,
  NSNumberFormatterRoundHalfDown,
  NSNumberFormatterRoundHalfUp
};
typedef NS_ENUM(NSUInteger, NSNumberFormatterBehavior) {
  NSNumberFormatterBehaviorDefault = 0,
  NSNumberFormatterBehavior10_4 = 1040,
};
@interface NSNumberFormatter : NSFormatter
@property NSFormattingContext formattingContext;
- (BOOL)getObjectValue:(out id _Nullable *_Nullable)obj
             forString:(NSString *)string
                 range:(inout nullable NSRange *)rangep
                 error:(out NSError **)error;
- (nullable NSString *)stringFromNumber:(NSNumber *)number;
- (nullable NSNumber *)numberFromString:(NSString *)string;
+ (NSString *)localizedStringFromNumber:(NSNumber *)num numberStyle:(NSNumberFormatterStyle)nstyle;
@property NSNumberFormatterStyle numberStyle;
@property(null_resettable, copy) NSLocale *locale;
@property BOOL generatesDecimalNumbers;
@property NSNumberFormatterBehavior formatterBehavior;
@property(null_resettable, copy) NSString *negativeFormat;
@property(null_resettable, copy) NSString *positiveFormat;
@property(nullable, copy) NSString *zeroSymbol;
@property(nullable, copy) NSString *nilSymbol;
@property(null_resettable, copy) NSString *notANumberSymbol;
@property(copy) NSString *positiveInfinitySymbol, *negativeInfinitySymbol;
@property(null_resettable, copy) NSString *positivePrefix, *positiveSuffix, *negativePrefix, *negativeSuffix;
@property(null_resettable, copy) NSString *currencyCode;
@property(null_resettable, copy) NSString *currencySymbol, *internationalCurrencySymbol, *percentSymbol, *perMillSymbol,
    *minusSign, *plusSign, *exponentSymbol, *decimalSeparator, *currencyDecimalSeparator, *groupingSeparator,
    *currencyGroupingSeparator, *paddingCharacter;
@property BOOL usesGroupingSeparator;
@property BOOL alwaysShowsDecimalSeparator;
@property NSUInteger groupingSize, secondaryGroupingSize;
@property(nullable, copy) NSNumber *multiplier;
@property NSUInteger formatWidth;
@property NSNumberFormatterPadPosition paddingPosition;
@property NSNumberFormatterRoundingMode roundingMode;
@property(null_resettable, copy) NSNumber *roundingIncrement;
@property NSUInteger minimumIntegerDigits, maximumIntegerDigits, minimumFractionDigits, maximumFractionDigits;
@property(nullable, copy) NSNumber *minimum, *maximum;
@property(getter=isLenient) BOOL lenient;
@property BOOL usesSignificantDigits;
@property NSUInteger minimumSignificantDigits, maximumSignificantDigits;
@property(getter=isPartialStringValidationEnabled) BOOL partialStringValidationEnabled;
@property BOOL allowsFloats;
@end
NS_ASSUME_NONNULL_END
#endif
