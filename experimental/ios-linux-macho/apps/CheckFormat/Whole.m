// What concerns every class of the folder: archives, copies, and use from several threads at once.
#import "Check.h"
#include <stdlib.h>

void CheckArchive(void) {
  NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"Hello wörld" attributes:@{
    @"a": @1
  }];
  [text addAttribute:@"b" value:@"two" range:NSMakeRange(6, 5)];
  NSMutableIndexSet *indexes = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(3, 4)];
  [indexes addIndex:100];
  NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierISO8601];
  calendar.timeZone = Zone(@"Asia/Tokyo");
  calendar.firstWeekday = 7;
  NSDateComponents *parts = [NSDateComponents new];
  parts.year = 2023, parts.hour = 5;
  NSUInteger path[] = {1, 2, 3};
  NSArray *all = @[
    [NSDate dateWithTimeIntervalSinceReferenceDate:710193600.25],
    [[NSUUID alloc] initWithUUIDString:@"E621E1F8-C36C-495A-93FC-0C247A3E6E5F"], [text copy], [indexes copy],
    [NSIndexPath indexPathWithIndexes:path length:3], [NSDecimalNumber decimalNumberWithString:@"-12.345"],
    Locale(@"de_DE"), Zone(@"Europe/Paris"), calendar, parts,
    [[NSDateInterval alloc] initWithStartDate:[NSDate dateWithTimeIntervalSinceReferenceDate:5] duration:60],
    [[NSMeasurement alloc] initWithDoubleValue:5 unit:NSUnitLength.miles], NSUnitTemperature.celsius,
    [NSCharacterSet characterSetWithCharactersInString:@"aé😀"], NSCharacterSet.decimalDigitCharacterSet
  ];
  for (id object in all) {
    NSString *name = NSStringFromClass([object class]);
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:&error];
    if (!data) Same(__FILE__, __LINE__, [@"archiving " stringByAppendingString:name], error, nil);
    if (!data) continue;
    id back = [NSKeyedUnarchiver
        unarchivedObjectOfClasses:[NSSet setWithObjects:[object class], NSString.class, NSNumber.class, nil]
                         fromData:data
                            error:&error];
    if (!back) back = error;
    Same(__FILE__, __LINE__, [@"unarchiving " stringByAppendingString:name], back, object);
    Same(__FILE__, __LINE__, [@"copy of " stringByAppendingString:name], [object copy], object);
    if ([[object copy] hash] != [object hash])
      Report(__FILE__, __LINE__, [@"hash of a copy of " stringByAppendingString:name], nil);
  }
}

void CheckThreads(void) {
  NSDateFormatter *dates = [NSDateFormatter new];
  dates.locale = Locale(@"en_US");
  dates.timeZone = Zone(@"America/Los_Angeles");
  dates.dateStyle = NSDateFormatterFullStyle;
  NSNumberFormatter *numbers = [NSNumberFormatter new];
  numbers.locale = Locale(@"de_DE");
  numbers.numberStyle = NSNumberFormatterCurrencyStyle;
  NSDate *d = At(@"2023-07-04 22:08:09", @"GMT");
  __block _Atomic int wrong = 0;
  dispatch_group_t group = dispatch_group_create();
  for (int t = 0; t < 6; t++) {
    dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
      static NSString *const ids[] = {@"en_US", @"de_DE", @"fr_FR", @"ja_JP", @"ru_RU", @"zh_CN"};
      for (int i = 0; i < 100; i++) {
        @autoreleasepool {
          if (![[dates stringFromDate:d] isEqualToString:@"Tuesday, July 4, 2023"]) wrong++;
          if (![[numbers stringFromNumber:@1234.5] isEqualToString:@"1.234,50" NB @"€"]) wrong++;
          if (![[dates dateFromString:@"Tuesday, July 4, 2023"] isEqual:At(@"2023-07-04", @"America/Los_Angeles")])
            wrong++;
          NSDateFormatter *own = [NSDateFormatter new];
          own.locale = Locale(ids[(t + i) % 6]);
          [own setLocalizedDateFormatFromTemplate:@"yMMMEdjmm"];
          if (![own stringFromDate:d].length) wrong++;
          if (![[NSCalendar currentCalendar] startOfDayForDate:d]) wrong++;
        }
      }
    });
  }
  dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
  EQN((int)wrong, 0);

  // How long the usual things take: an app makes a formatter for each row of a table.
  NSDate *start = NSDate.date;
  for (int i = 0; i < 1000; i++) {
    @autoreleasepool {
      NSDateFormatter *f = [NSDateFormatter new];
      f.dateStyle = NSDateFormatterMediumStyle;
      f.timeStyle = NSDateFormatterShortStyle;
      [f stringFromDate:d];
    }
  }
  NSTimeInterval made = -start.timeIntervalSinceNow;
  start = NSDate.date;
  for (int i = 0; i < 1000; i++) {
    @autoreleasepool {
      NSNumberFormatter *f = [NSNumberFormatter new];
      f.numberStyle = NSNumberFormatterCurrencyStyle;
      [f stringFromNumber:@(i * 1.1)];
    }
  }
  NSLog(@"1000 new date formatters %.0f ms, number formatters %.0f ms", made * 1000,
        -start.timeIntervalSinceNow * 1000);
}

static NSString *random_text(const char *letters, int most) {
  NSString *all = @(letters);
  NSMutableString *s = [NSMutableString string];
  for (int n = random() % (most + 1); n > 0; n--) [s appendFormat:@"%C", [all characterAtIndex:random() % all.length]];
  return s;
}

// Odd input: nothing may crash, hang or raise. CHECK_SEED gives other input, and more of it.
void CheckOdd(void) {
  const char *seed = getenv("CHECK_SEED");
  int rounds = seed ? 1500 : 300;
  srandom(seed ? atoi(seed) : 11);
  NSArray *ids = @[
    @"en_US", @"de_DE", @"ja_JP", @"zh_TW", @"", @"xx", @"_", @"en__POSIX", @"zh-Hant-HK", @"sr@calendar=buddhist",
    @"a-b-c-d-e"
  ];
  const double times[] = {0, 1e300, -1e300, NAN, INFINITY, -63114076800, 64092211200, -9e15, 9e15, 0.1};
  NSCalendar *c = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
  c.timeZone = Zone(@"America/New_York");
  NSCalendarUnit all = 0xfffe & ~(1 << 8);
  for (int i = 0; i < rounds; i++) {
    @autoreleasepool {
      NSLocale *locale = Locale(ids[random() % ids.count]);
      NSDate *date = [NSDate dateWithTimeIntervalSinceReferenceDate:i % 7 ? (double)random() - 5e8 : times[i / 7 % 10]];
      NSDateFormatter *f = [NSDateFormatter new];
      f.locale = locale;
      f.lenient = i & 1;
      f.dateFormat = random_text("yyyyMMMMddEEhhHHmmssSSaazzZZXxOvVGQqLcewWDFkKBb'' -/:.,Rj\u00e9\U0001f600", 14);
      NSString *text = [f stringFromDate:date];
      [f dateFromString:text];
      [f dateFromString:random_text("0123456789 -/:.,TZ+ampmJulMonday\u5348", 20)];
      [f setLocalizedDateFormatFromTemplate:random_text("yMdEjhHmsaBGzvQwLcSJC", 8)];
      [f stringFromDate:date];
      NSNumberFormatter *n = [NSNumberFormatter new];
      n.locale = locale;
      n.numberStyle = random() % 11;
      [n stringFromNumber:@(times[i % 10])];
      n.positiveFormat = random_text("##00,.;%\u00a4E+-'@abc", 12);
      n.maximumFractionDigits = random() % 400;
      n.minimumIntegerDigits = random() % 400;
      text = [n stringFromNumber:@(i % 3 ? random() / 1e4 : times[i % 10])];
      [n numberFromString:text];
      [n numberFromString:random_text("0123456789.,-+E%$\u00a4()", 12)];
      (void)[NSDecimalNumber decimalNumberWithString:random_text("0123456789.-+eE", 60)].stringValue;
      NSScanner *s = [NSScanner scannerWithString:random_text("0123456789.,-+eExX abc\n", 20)];
      while (!s.atEnd && ([s scanDouble:NULL] || [s scanHexLongLong:NULL] || [s scanUpToString:@"a" intoString:NULL] ||
                          [s scanString:@"a" intoString:NULL])) {}
      NSDateComponents *p = [c components:all fromDate:date];
      [c dateFromComponents:p];
      [c components:NSCalendarUnitYear | NSCalendarUnitDay fromDate:date toDate:NSDate.date options:0];
      [c nextDateAfterDate:date matchingUnit:NSCalendarUnitHour value:random() % 30 options:NSCalendarMatchNextTime];
      NSDateComponentsFormatter *d = [NSDateComponentsFormatter new];
      d.unitsStyle = random() % 6;
      d.allowedUnits = random() & all &
                       (NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitHour |
                        NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitWeekOfMonth);
      [d stringFromTimeInterval:i % 3 ? random() % 100000 : times[i % 10]];
      [NSByteCountFormatter stringFromByteCount:((long long)random() << 33) + random() countStyle:random() % 4];
      [[NSISO8601DateFormatter new] dateFromString:random_text("0123456789-:TZ+.", 25)];
      (void)[[NSUUID alloc] initWithUUIDString:random_text("0123456789abcdef-", 40)];
      [locale localizedStringForLocaleIdentifier:random_text("enUSzh_-@=TWHant", 12)];
      [NSTimeZone timeZoneWithName:random_text("GMT+-0123456789:/", 10)];
      NSDateIntervalFormatter *between = [NSDateIntervalFormatter new];
      between.locale = locale;
      between.dateTemplate = random_text("yMdEjmsz", 6);
      [between stringFromDate:date toDate:[NSDate dateWithTimeIntervalSinceReferenceDate:times[i % 10]]];
      gChecks++;
    }
  }
}
