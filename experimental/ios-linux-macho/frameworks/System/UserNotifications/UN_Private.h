#import <UserNotifications/UserNotifications.h>
#import "ApxSystem_Private.h"

// Every value of this framework to and from a property list: what it is copied, compared, archived and saved by.
@protocol ApxPlistValue
- (NSDictionary *)_apxPlist;
- (instancetype)initWithApxPlist:(NSDictionary *)d;
@end
#define APX_PLIST_VALUE \
  + (BOOL)supportsSecureCoding { return YES; } \
  - (id)copyWithZone:(NSZone *)zone { return self; } \
  APX_PLIST_VALUE_BUT_COPY
#define APX_PLIST_VALUE_BUT_COPY \
  -(instancetype)initWithCoder : (NSCoder *)coder { \
    NSSet *kinds = [NSSet setWithObjects:[NSDictionary class], [NSArray class], [NSString class], [NSNumber class], \
                                         [NSDate class], [NSData class], nil]; \
    NSDictionary *d = [coder decodeObjectOfClasses:kinds forKey:@"value"]; \
    return d ? [self initWithApxPlist:d] : nil; \
  } \
  -(void)encodeWithCoder : (NSCoder *)coder { \
    [coder encodeObject:[self _apxPlist] forKey:@"value"]; \
  } \
  -(BOOL)isEqual : (id)other { \
    return other == self || \
           ([other respondsToSelector:@selector(_apxPlist)] && [[self _apxPlist] isEqual:[other _apxPlist]]); \
  } \
  -(NSUInteger)hash { \
    return [self _apxPlist].hash; \
  } \
  -(NSString *)description { \
    return [NSString stringWithFormat:@"<%@: %p; %@>", NSStringFromClass([self class]), self, [self _apxPlist]]; \
  }

@interface UNNotificationSound () <ApxPlistValue>
@end
@interface UNNotificationAttachment () <ApxPlistValue>
@end
@interface UNNotificationContent () <ApxPlistValue> {
 @protected
  NSArray<UNNotificationAttachment *> *_attachments;
  NSNumber *_badge;
  NSString *_body, *_categoryIdentifier, *_launchImageName, *_subtitle, *_threadIdentifier, *_title, *_summaryArgument,
      *_targetContentIdentifier, *_filterCriteria;
  UNNotificationSound *_sound;
  NSDictionary *_userInfo;
  NSUInteger _summaryArgumentCount;
  UNNotificationInterruptionLevel _interruptionLevel;
  double _relevanceScore;
}
@end
@interface UNNotificationTrigger () <ApxPlistValue> {
 @package
  BOOL _repeats;
}
+ (UNNotificationTrigger *)_apxTriggerWithPlist:(NSDictionary *)d;
- (NSDate *)_apxNextAfter:(NSDate *)date;
- (NSDate *)_apxNextFor:(NSDate *)added after:(NSDate *)date;  // of a request added then; nil: never again
@end
@interface UNNotificationRequest () <ApxPlistValue>
@end
@interface UNNotification () <ApxPlistValue>
- (instancetype)initWithApxRequest:(UNNotificationRequest *)request date:(NSDate *)date;
@end
@interface UNNotificationResponse () <ApxPlistValue>
+ (instancetype)_apxResponseTo:(UNNotification *)notification action:(NSString *)action text:(NSString *)text;
@end

// The banner at the top of the screen. `chosen` gets the action's identifier (and the text of a text input action).
void ApxBannerShow(UNNotification *notification, UNNotificationCategory *category,
                   void (^chosen)(NSString *action, NSString *text));
void ApxBannerWithdraw(NSArray<NSString *> *identifiers);  // nil: any
