// What the system says when the date changes: because a day ends, or because a test set the clock (runtime/clock.c).
#import "format/Format_Private.h"
#import "ApxLoop.h"
#include "apx.h"

NSNotificationName const APXClockDidChange = @"_ApxClockDidChange";
extern void ApxSignificantTimeChange(void);  // UIKit's UIApplication.m

static long gDay = LONG_MIN;  // the calendar day that the app was told of last, or that was when it started
static unsigned gWatch;       // which of the calls for a day's end counts
static long day_at(CFAbsoluteTime t) { return APXFieldsAt(t, NSTimeZone.defaultTimeZone).days; }
static void watch(void);
// Main thread. Documented: one notification for all the days that went by meanwhile.
static void day_may_have_changed(BOOL significant) {
  long now = day_at(CFAbsoluteTimeGetCurrent());
  BOOL changed = now != gDay;
  gDay = now;
  if (changed) [NSNotificationCenter.defaultCenter postNotificationName:NSCalendarDayChangedNotification object:nil];
  if (changed || significant) ApxSignificantTimeChange();
  watch();
}
// For the end of the day, or the change to or from daylight saving time when that is before.
static void watch(void) {
  NSTimeZone *zone = NSTimeZone.defaultTimeZone;
  CFAbsoluteTime now = CFAbsoluteTimeGetCurrent(), next = APXReferenceFromLocal((double)(day_at(now) + 1) * 86400, zone, NO);
  NSDate *shift = [zone nextDaylightSavingTimeTransitionAfterDate:[NSDate dateWithTimeIntervalSinceReferenceDate:now]];
  if (shift && shift.timeIntervalSinceReferenceDate > now) next = MIN(next, shift.timeIntervalSinceReferenceDate);
  if (!(next > now)) next = now + 3600;
  struct timespec at = {(time_t)ceil(next) + UNIX_TO_REFERENCE, 0};
  unsigned mine = ++gWatch;
  dispatch_after(dispatch_walltime(&at, 0), dispatch_get_main_queue(), ^{ if (mine == gWatch) day_may_have_changed(YES); });
}
void APXTimeZoneChanged(void) {  // the command `timezone`: it may be another day there
  if (gDay == LONG_MIN) gDay = day_at(CFAbsoluteTimeGetCurrent());
  day_may_have_changed(YES);
}
static void clock_changed(double by) {
  if (gDay == LONG_MIN) gDay = day_at(CFAbsoluteTimeGetCurrent() - by);
  APXRunLoopsClockChanged(by);
  [NSNotificationCenter.defaultCenter postNotificationName:APXClockDidChange object:nil userInfo:@{@"by" : @(by)}];
  if (!by) return;  // it stands, or goes on: nobody set it
  [NSNotificationCenter.defaultCenter postNotificationName:NSSystemClockDidChangeNotification object:nil];
  // UNDOCUMENTED: what else than a new day, a carrier's time and daylight saving time is significant. Here every date that is set.
  day_may_have_changed(YES);
}
__attribute__((constructor)) static void start(void) {
  apx_clock_observe(clock_changed);
  // Not while the app starts.
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    if (gDay == LONG_MIN) gDay = day_at(CFAbsoluteTimeGetCurrent());
    watch();
  });
}
