// What concerns every class of the folder: archives, copies, and use from several threads at once.
#import "Check.h"

void CheckArchive(void) {
  NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"Hello wörld" attributes:@{@"a" : @1}];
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
    [NSDate dateWithTimeIntervalSinceReferenceDate:710193600.25], [[NSUUID alloc] initWithUUIDString:@"E621E1F8-C36C-495A-93FC-0C247A3E6E5F"],
    [text copy], [indexes copy], [NSIndexPath indexPathWithIndexes:path length:3], [NSDecimalNumber decimalNumberWithString:@"-12.345"],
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
    id back = [NSKeyedUnarchiver unarchivedObjectOfClasses:[NSSet setWithObjects:[object class], NSString.class, NSNumber.class, nil] fromData:data error:&error];
    if (!back) back = error;
    Same(__FILE__, __LINE__, [@"unarchiving " stringByAppendingString:name], back, object);
    Same(__FILE__, __LINE__, [@"copy of " stringByAppendingString:name], [object copy], object);
    if ([[object copy] hash] != [object hash]) Report(__FILE__, __LINE__, [@"hash of a copy of " stringByAppendingString:name], nil);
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
          if (![[dates dateFromString:@"Tuesday, July 4, 2023"] isEqual:At(@"2023-07-04", @"America/Los_Angeles")]) wrong++;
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
  NSLog(@"1000 new date formatters %.0f ms, number formatters %.0f ms", made * 1000, -start.timeIntervalSinceNow * 1000);
}
