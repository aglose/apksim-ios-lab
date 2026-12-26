#import <EventKit/EventKit.h>
#import "ApxSystem_Private.h"

NSString *const EKErrorDomain = @"EKErrorDomain";
NSString *const EKEventStoreChangedNotification = @"EKEventStoreChangedNotification";

@implementation EKObject
- (BOOL)hasChanges { return YES; }
- (BOOL)isNew { return YES; }
- (void)reset {}
@end
@implementation EKSource
@end
@implementation EKCalendar
+ (EKCalendar *)calendarForEntityType:(EKEntityType)type eventStore:(EKEventStore *)store {
  EKCalendar *c = [self new];
  c->_calendarIdentifier = [NSUUID UUID].UUIDString;
  return c;
}
- (BOOL)allowsContentModifications { return YES; }
- (void)setCGColor:(CGColorRef)color {
  CGColorRetain(color);
  CGColorRelease(_CGColor);
  _CGColor = color;
}
- (void)dealloc { CGColorRelease(_CGColor); }
@end
@implementation EKAlarm
+ (EKAlarm *)alarmWithAbsoluteDate:(NSDate *)date {
  EKAlarm *a = [self new];
  a.absoluteDate = date;
  return a;
}
+ (EKAlarm *)alarmWithRelativeOffset:(NSTimeInterval)offset {
  EKAlarm *a = [self new];
  a.relativeOffset = offset;
  return a;
}
- (id)copyWithZone:(NSZone *)zone {
  EKAlarm *a = [EKAlarm new];
  a.absoluteDate = _absoluteDate;
  a.relativeOffset = _relativeOffset;
  return a;
}
@end
@implementation EKCalendarItem
- (instancetype)init {
  if ((self = [super init])) _calendarItemIdentifier = [NSUUID UUID].UUIDString;
  return self;
}
- (void)addAlarm:(EKAlarm *)alarm { self.alarms = [self.alarms ?: @[] arrayByAddingObject:alarm]; }
@end
@implementation EKEvent
+ (EKEvent *)eventWithEventStore:(EKEventStore *)store { return [self new]; }
- (NSDate *)occurrenceDate { return self.startDate; }  // there are no events that repeat
@end
@implementation EKReminder
+ (EKReminder *)reminderWithEventStore:(EKEventStore *)store { return [self new]; }
@end

static BOOL refuse(NSError **error, EKErrorCode code, NSString *why) {
  if (error) *error = [NSError errorWithDomain:EKErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : why}];
  return NO;
}
@implementation EKEventStore
static NSString *serviceOf(EKEntityType type) { return type == EKEntityTypeReminder ? @"reminders" : @"calendar"; }
+ (EKAuthorizationStatus)authorizationStatusForEntityType:(EKEntityType)type {
  NSInteger all = ApxPermission(serviceOf(type)), add = type == EKEntityTypeEvent ? ApxPermission(@"calendar-add") : 0;
  return all > 0       ? EKAuthorizationStatusFullAccess
         : add > 0     ? EKAuthorizationStatusWriteOnly
         : all || add  ? EKAuthorizationStatusDenied
                       : EKAuthorizationStatusNotDetermined;
}
// The right to add events is a question of its own, and who has it may still be asked for the rest.
static void ask(EKEntityType type, BOOL add, NSString *usageKey,
                EKEventStoreRequestAccessCompletionHandler completion) {
  void (^done)(NSInteger) = ^(NSInteger a) {
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ if (completion) completion(a > 0, nil); });
  };
  EKAuthorizationStatus now = [EKEventStore authorizationStatusForEntityType:type];
  if (add && now != EKAuthorizationStatusNotDetermined) done(now == EKAuthorizationStatusDenied ? -1 : 1);
  else if (now == EKAuthorizationStatusDenied) done(-1);
  else
    ApxPermissionAskSimple(add ? @"calendar-add" : serviceOf(type), usageKey,
                           add                            ? @"Add to Your Calendar"
                           : type == EKEntityTypeReminder ? @"Access Your Reminders"
                                                          : @"Access Your Calendar", done);
}
- (void)requestAccessToEntityType:(EKEntityType)type completion:(EKEventStoreRequestAccessCompletionHandler)completion {
  NSString *usageKey = type == EKEntityTypeReminder ? @"NSRemindersUsageDescription" : @"NSCalendarsUsageDescription";
  ask(type, NO, usageKey, completion);
}
- (void)requestFullAccessToEventsWithCompletion:(EKEventStoreRequestAccessCompletionHandler)completion {
  ask(EKEntityTypeEvent, NO, @"NSCalendarsFullAccessUsageDescription", completion);
}
- (void)requestWriteOnlyAccessToEventsWithCompletion:(EKEventStoreRequestAccessCompletionHandler)completion {
  ask(EKEntityTypeEvent, YES, @"NSCalendarsWriteOnlyAccessUsageDescription", completion);
}
- (void)requestFullAccessToRemindersWithCompletion:(EKEventStoreRequestAccessCompletionHandler)completion {
  ask(EKEntityTypeReminder, NO, @"NSRemindersFullAccessUsageDescription", completion);
}
- (NSArray *)sources { return @[]; }
- (NSArray *)calendarsForEntityType:(EKEntityType)type { return @[]; }
- (EKCalendar *)defaultCalendarForNewEvents { return nil; }
- (EKCalendar *)defaultCalendarForNewReminders { return nil; }
- (EKCalendar *)calendarWithIdentifier:(NSString *)identifier { return nil; }
- (BOOL)saveCalendar:(EKCalendar *)calendar commit:(BOOL)commit error:(NSError **)error {
  apx_gap("EventKit: saving (it fails)");
  return refuse(error, EKErrorInternalFailure, @"Calendars cannot be saved here.");
}
- (BOOL)saveEvent:(EKEvent *)event span:(EKSpan)span error:(NSError **)error {
  if (!event.calendar) return refuse(error, EKErrorNoCalendar, @"No calendar has been set.");
  if (!event.startDate) return refuse(error, EKErrorNoStartDate, @"No start date has been set.");
  if (!event.endDate) return refuse(error, EKErrorNoEndDate, @"No end date has been set.");
  if ([event.endDate compare:event.startDate] == NSOrderedAscending)
    return refuse(error, EKErrorDatesInverted, @"The start date must be before the end date.");
  apx_gap("EventKit: saving (it fails)");
  return refuse(error, EKErrorInternalFailure, @"Events cannot be saved here.");
}
- (BOOL)saveEvent:(EKEvent *)event span:(EKSpan)span commit:(BOOL)commit error:(NSError **)error {
  return [self saveEvent:event span:span error:error];
}
- (BOOL)removeEvent:(EKEvent *)event span:(EKSpan)span error:(NSError **)error {
  return refuse(error, EKErrorEventNotMutable, @"That event does not belong to that event store.");
}
- (EKEvent *)eventWithIdentifier:(NSString *)identifier { return nil; }
- (NSArray *)eventsMatchingPredicate:(NSPredicate *)predicate { return @[]; }
- (NSPredicate *)predicateForEventsWithStartDate:(NSDate *)start endDate:(NSDate *)end calendars:(NSArray *)calendars {
  return [NSPredicate predicateWithValue:NO];
}
- (BOOL)saveReminder:(EKReminder *)reminder commit:(BOOL)commit error:(NSError **)error {
  if (!reminder.calendar) return refuse(error, EKErrorNoCalendar, @"No calendar has been set.");
  apx_gap("EventKit: saving (it fails)");
  return refuse(error, EKErrorInternalFailure, @"Reminders cannot be saved here.");
}
- (NSPredicate *)predicateForRemindersInCalendars:(NSArray *)calendars { return [NSPredicate predicateWithValue:NO]; }
- (id)fetchRemindersMatchingPredicate:(NSPredicate *)predicate
                           completion:(void (^)(NSArray<EKReminder *> *))completion {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ completion(@[]); });
  return [NSObject new];
}
- (BOOL)commit:(NSError **)error { return YES; }
- (void)reset {}
@end
