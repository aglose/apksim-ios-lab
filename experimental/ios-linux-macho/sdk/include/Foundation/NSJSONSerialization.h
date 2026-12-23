#ifndef APX_NSJSONSERIALIZATION_H
#define APX_NSJSONSERIALIZATION_H
#include <Foundation/NSObject.h>
@class NSError, NSData;
NS_ASSUME_NONNULL_BEGIN
typedef NS_OPTIONS(NSUInteger, NSJSONReadingOptions) {
  NSJSONReadingMutableContainers = (1UL << 0),
  NSJSONReadingMutableLeaves = (1UL << 1),
  NSJSONReadingFragmentsAllowed = (1UL << 2),
  NSJSONReadingJSON5Allowed = (1UL << 3),
  NSJSONReadingTopLevelDictionaryAssumed = (1UL << 4),
  NSJSONReadingAllowFragments = NSJSONReadingFragmentsAllowed,
};
typedef NS_OPTIONS(NSUInteger, NSJSONWritingOptions) {
  NSJSONWritingPrettyPrinted = (1UL << 0),
  NSJSONWritingSortedKeys = (1UL << 1),
  NSJSONWritingFragmentsAllowed = (1UL << 2),
  NSJSONWritingWithoutEscapingSlashes = (1UL << 3),
};
@interface NSJSONSerialization : NSObject
+ (BOOL)isValidJSONObject:(id)obj;
+ (nullable NSData *)dataWithJSONObject:(id)obj options:(NSJSONWritingOptions)opt error:(NSError **)error;
+ (nullable id)JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)opt error:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
#endif
