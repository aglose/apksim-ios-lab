// Diary: what the Health store keeps and answers in the cases that a fitness app seldom sees: parts of correlations, newer versions,
// deletions, the time that a value counts, anchors over a restart. Each button does one thing; check.py goes between them.
#import <HealthKit/HealthKit.h>
#import <UIKit/UIKit.h>

@interface Diary : UIViewController <HKLiveWorkoutBuilderDelegate>
@end

static HKHealthStore *gStore;
static HKQuantityType *quantity(HKQuantityTypeIdentifier id) { return [HKObjectType quantityTypeForIdentifier:id]; }
static HKQuantitySample *sampleOf(HKQuantityTypeIdentifier id, NSString *unit, double value, NSDate *start, NSDate *end, NSDictionary *metadata) {
  return [HKQuantitySample quantitySampleWithType:quantity(id) quantity:[HKQuantity quantityWithUnit:[HKUnit unitFromString:unit] doubleValue:value]
                                        startDate:start endDate:end metadata:metadata];
}
// The store's calls, waited for. Not on the main thread.
static void await(void (^start)(void (^done)(void))) {
  dispatch_semaphore_t s = dispatch_semaphore_create(0);
  start(^{ dispatch_semaphore_signal(s); });
  dispatch_semaphore_wait(s, DISPATCH_TIME_FOREVER);
}
static NSError *save(NSArray *objects) {
  __block NSError *e;
  await(^(void (^done)(void)) {
    [gStore saveObjects:objects withCompletion:^(BOOL ok, NSError *error) {
      e = error;
      done();
    }];
  });
  return e;
}
static NSArray *samples(HKSampleType *type, NSPredicate *predicate) {
  __block NSArray *all;
  await(^(void (^done)(void)) {
    [gStore executeQuery:[[HKSampleQuery alloc] initWithSampleType:type predicate:predicate limit:HKObjectQueryNoLimit sortDescriptors:nil
                                                    resultsHandler:^(HKSampleQuery *q, NSArray *found, NSError *error) {
                                                      all = found;
                                                      done();
                                                    }]];
  });
  return all;
}
static HKStatistics *statistics(HKQuantityTypeIdentifier id, HKStatisticsOptions options, NSPredicate *predicate) {
  __block HKStatistics *all;
  await(^(void (^done)(void)) {
    [gStore executeQuery:[[HKStatisticsQuery alloc] initWithQuantityType:quantity(id) quantitySamplePredicate:predicate options:options
                                                       completionHandler:^(HKStatisticsQuery *q, HKStatistics *found, NSError *error) {
                                                         all = found;
                                                         done();
                                                       }]];
  });
  return all;
}
static NSInteger deleteAll(HKObjectType *type, NSPredicate *predicate, NSError **error) {
  __block NSInteger n;
  __block NSError *e;
  await(^(void (^done)(void)) {
    [gStore deleteObjectsOfType:type predicate:predicate withCompletion:^(BOOL ok, NSUInteger count, NSError *problem) {
      n = ok ? (NSInteger)count : -1;
      e = problem;
      done();
    }];
  });
  if (error) *error = e;
  return n;
}

@implementation Diary {
  UIStackView *_stack;
  UILabel *_said, *_live;
  HKWorkoutSession *_session;
  HKLiveWorkoutBuilder *_builder;
  id _updates;
  NSMutableArray<NSString *> *_told;
}

- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = UIColor.systemBackgroundColor;
  gStore = [HKHealthStore new];
  _stack = [[UIStackView alloc] initWithFrame:CGRectInset(self.view.bounds, 16, 60)];
  _stack.axis = UILayoutConstraintAxisVertical;
  _stack.distribution = UIStackViewDistributionFillEqually;
  [self.view addSubview:_stack];
  for (NSString *name in @[ @"Correlations", @"Versions", @"Values", @"Start", @"Pause", @"Resume", @"Finish", @"Remember", @"News", @"Watch days", @"Ask", @"Delete pressure" ]) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:name forState:UIControlStateNormal];
    [b addTarget:self action:NSSelectorFromString([[[name componentsSeparatedByString:@" "].firstObject lowercaseString] stringByAppendingString:@"Now"])
        forControlEvents:UIControlEventTouchUpInside];
    [_stack addArrangedSubview:b];
  }
  _said = [UILabel new];
  _said.numberOfLines = 0;
  _live = [UILabel new];
  [_stack addArrangedSubview:_said];
  [_stack addArrangedSubview:_live];
  HKAuthorizationStatus a = [gStore authorizationStatusForType:quantity(HKQuantityTypeIdentifierHeartRate)];
  _said.text = [NSString stringWithFormat:@"Began %@", a == HKAuthorizationStatusSharingAuthorized ? @"allowed" : a ? @"denied" : @"not asked"];
  _live.text = @"-";
}
- (void)say:(NSString *)text {
  dispatch_async(dispatch_get_main_queue(), ^{ self->_said.text = text; });
}
// What does not hold, by name.
- (void)check:(NSString *)name with:(void (^)(void (^expect)(BOOL, NSString *, id)))body {
  _said.text = @"...";
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSMutableArray *wrong = [NSMutableArray array];
    @try {
      body(^(BOOL ok, NSString *what, id is) {
        if (!ok) [wrong addObject:[NSString stringWithFormat:@"%@ (%@)", what, is]];
      });
    } @catch (NSException *e) {
      [wrong addObject:e.reason];
    }
    [self say:wrong.count ? [NSString stringWithFormat:@"%@ wrong: %@", name, [wrong componentsJoinedByString:@"; "]] : [name stringByAppendingString:@" right"]];
  });
}

static HKQuantityTypeIdentifier const S = @"HKQuantityTypeIdentifierBloodPressureSystolic", D = @"HKQuantityTypeIdentifierBloodPressureDiastolic";
static HKCorrelation *pressure(double systolic, double diastolic, NSDate *at) {
  return [HKCorrelation correlationWithType:[HKObjectType correlationTypeForIdentifier:HKCorrelationTypeIdentifierBloodPressure] startDate:at endDate:at
                                    objects:[NSSet setWithArray:@[ sampleOf(S, @"mmHg", systolic, at, at, nil), sampleOf(D, @"mmHg", diastolic, at, at, nil) ]]];
}
- (void)correlationsNow {
  [self check:@"Correlations" with:^(void (^expect)(BOOL, NSString *, id)) {
    NSDate *at = [NSDate dateWithTimeIntervalSinceNow:-1000];
    HKSampleType *both = [HKObjectType correlationTypeForIdentifier:HKCorrelationTypeIdentifierBloodPressure];
    HKQuantitySample *alone = sampleOf(S, @"mmHg", 131, at, at, nil);
    HKCorrelation *pair = pressure(120, 80, at);
    NSError *error = save(@[ alone, pair ]);
    expect(!error, @"saving", error);
    NSArray *single = samples(quantity(S), [HKQuery predicateForObjectsWithNoCorrelation]);
    expect([single isEqual:@[ alone ]], @"without a correlation", single);
    NSArray *in = samples(quantity(S), [NSPredicate predicateWithFormat:@"%K == %@", HKPredicateKeyPathCorrelation, pair]);
    expect(in.count == 1 && ![in containsObject:alone], @"of the correlation", in);

    // A part that is deleted is no part any more.
    NSInteger n = deleteAll(quantity(S), [HKQuery predicateForObjectsWithUUIDs:[NSSet setWithArray:[in valueForKey:@"UUID"]]], NULL);
    HKCorrelation *left = samples(both, nil).firstObject;
    expect(n == 1 && left.objects.count == 1 && ![left objectsForType:quantity(S)].count, @"after deleting a part", left.objects);
    expect(pair.objects.count == 2, @"the app's own does not change", pair.objects);
    deleteAll(quantity(D), nil, NULL);
    expect(!samples(both, nil).count, @"without its parts it is gone", samples(both, nil));

    // Workouts in a format of the app's own.
    HKWorkout *w = [HKWorkout workoutWithActivityType:HKWorkoutActivityTypeRunning startDate:at endDate:[at dateByAddingTimeInterval:60]];
    HKQuantitySample *mine = sampleOf(HKQuantityTypeIdentifierDistanceCycling, @"m", 5, at, at, nil);
    save(@[ w, sampleOf(HKQuantityTypeIdentifierDistanceCycling, @"m", 6, at, at, nil) ]);
    await(^(void (^done)(void)) { [gStore addSamples:@[ mine ] toWorkout:w completion:^(BOOL ok, NSError *e) { done(); }]; });
    NSArray *of = samples(quantity(HKQuantityTypeIdentifierDistanceCycling), [NSPredicate predicateWithFormat:@"%K == %@", HKPredicateKeyPathWorkout, w]);
    expect([of isEqual:@[ mine ]], @"of a workout", of);

    // Summaries by their day.
    save(@[ sampleOf(HKQuantityTypeIdentifierActiveEnergyBurned, @"kcal", 9, [at dateByAddingTimeInterval:-3 * 86400], [at dateByAddingTimeInterval:-3 * 86400], nil) ]);
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDateComponents *day = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:[at dateByAddingTimeInterval:-3 * 86400]];
    day.calendar = calendar;
    for (NSString *format in @[ @"%K == %@", @"%K <= %@", @"%K < %@" ]) {
      __block NSArray *summaries;
      await(^(void (^done)(void)) {
        [gStore executeQuery:[[HKActivitySummaryQuery alloc] initWithPredicate:[NSPredicate predicateWithFormat:format, HKPredicateKeyPathDateComponents, day]
                                                                resultsHandler:^(HKActivitySummaryQuery *q, NSArray *found, NSError *e) {
                                                                  summaries = found;
                                                                  done();
                                                                }]];
      });
      expect(summaries.count == ![format isEqual:@"%K < %@"], [@"summaries " stringByAppendingString:format], summaries);
    }
    deleteAll(quantity(HKQuantityTypeIdentifierActiveEnergyBurned), nil, NULL);

    save(@[ sampleOf(HKQuantityTypeIdentifierBodyMass, @"kg", 70, at, at, @{@"com.example.score" : @5, @"plain" : @"Yes"}) ]);
    HKQuantityType *mass = quantity(HKQuantityTypeIdentifierBodyMass);
    NSUInteger dots = samples(mass, [HKQuery predicateForObjectsWithMetadataKey:@"com.example.score" operatorType:NSEqualToPredicateOperatorType value:@5]).count,
               more = samples(mass, [HKQuery predicateForObjectsWithMetadataKey:@"com.example.score" operatorType:NSGreaterThanPredicateOperatorType value:@5]).count,
               plain = samples(mass, [HKQuery predicateForObjectsWithMetadataKey:@"plain" operatorType:NSBeginsWithPredicateOperatorType value:@"Y"]).count,
               other = samples(mass, [HKQuery predicateForObjectsWithMetadataKey:@"other" operatorType:NSNotEqualToPredicateOperatorType value:@"Y"]).count;
    expect(dots == 1 && more == 0 && plain == 1 && other == 1, @"metadata", (@[ @(dots), @(more), @(plain), @(other) ]));
  }];
}

static HKCorrelation *meal(int version, double kcal, NSString *part) {
  NSDate *at = [NSDate dateWithTimeIntervalSinceNow:-600];
  NSDictionary *(^sync)(NSString *) = ^(NSString *id) { return id ? @{HKMetadataKeySyncIdentifier : id, HKMetadataKeySyncVersion : @(version)} : nil; };
  return [HKCorrelation correlationWithType:[HKObjectType correlationTypeForIdentifier:HKCorrelationTypeIdentifierFood] startDate:at endDate:at
                                    objects:[NSSet setWithObject:sampleOf(HKQuantityTypeIdentifierDietaryEnergyConsumed, @"kcal", kcal, at, at, sync(part))]
                                   metadata:sync(@"meal1")];
}
- (void)versionsNow {
  [self check:@"Versions" with:^(void (^expect)(BOOL, NSString *, id)) {
    HKQuantityType *type = quantity(HKQuantityTypeIdentifierDietaryEnergyConsumed);
    HKCorrelationType *food = [HKObjectType correlationTypeForIdentifier:HKCorrelationTypeIdentifierFood];
    HKUnit *kcal = HKUnit.kilocalorieUnit;
    double (^sum)(void) = ^{ return [statistics(HKQuantityTypeIdentifierDietaryEnergyConsumed, HKStatisticsOptionCumulativeSum, nil).sumQuantity doubleValueForUnit:kcal]; };
    save(@[ meal(1, 500, nil) ]);
    save(@[ meal(2, 600, nil) ]);
    expect(sum() == 600 && samples(food, nil).count == 1, @"a newer meal", @(sum()));
    save(@[ meal(1, 700, nil) ]);
    expect(sum() == 600, @"an older meal", @(sum()));
    // Parts with versions of their own.
    save(@[ meal(3, 610, @"plate") ]);
    save(@[ meal(4, 620, @"plate") ]);
    expect(sum() == 620, @"a newer meal with a newer plate", @(sum()));
    [self remember:type as:@"meal"];
    HKSample *plate = meal(5, 630, @"plate").objects.anyObject;
    save(@[ plate ]);
    HKCorrelation *has = samples(food, nil).firstObject;
    expect(sum() == 630 && [has.objects isEqual:[NSSet setWithObject:plate]], @"a newer plate alone, in the meal", has.objects);
    expect(samples(type, nil).count == 1, @"one plate", samples(type, nil));
  }];
}

- (void)valuesNow {
  [self check:@"Values" with:^(void (^expect)(BOOL, NSString *, id)) {
    HKUnit *beat = [HKUnit unitFromString:@"count/min"];
    NSDate *at = [NSDate dateWithTimeIntervalSinceNow:-5000];
    NSPredicate *then = [HKQuery predicateForSamplesWithStartDate:at endDate:[at dateByAddingTimeInterval:1000] options:0];
    NSMutableArray *all = [NSMutableArray array];
    for (int i = 0; i < 10; i++) [all addObject:sampleOf(HKQuantityTypeIdentifierHeartRate, @"count/min", 60, [at dateByAddingTimeInterval:i], [at dateByAddingTimeInterval:i], nil)];
    save(all);
    save(@[ sampleOf(HKQuantityTypeIdentifierHeartRate, @"count/min", 126, [at dateByAddingTimeInterval:20], [at dateByAddingTimeInterval:21], nil) ]);
    double mean = [statistics(HKQuantityTypeIdentifierHeartRate, HKStatisticsOptionDiscreteAverage, then).averageQuantity doubleValueForUnit:beat];
    expect(fabs(mean - 66) < 1e-6, @"ten moments and a second", @(mean));
    save(@[ sampleOf(HKQuantityTypeIdentifierHeartRate, @"count/min", 90, [at dateByAddingTimeInterval:2000], [at dateByAddingTimeInterval:2003], nil),
            sampleOf(HKQuantityTypeIdentifierHeartRate, @"count/min", 50, [at dateByAddingTimeInterval:2003], [at dateByAddingTimeInterval:2004], nil) ]);
    then = [HKQuery predicateForSamplesWithStartDate:[at dateByAddingTimeInterval:1999] endDate:[at dateByAddingTimeInterval:2010] options:0];
    mean = [statistics(HKQuantityTypeIdentifierHeartRate, HKStatisticsOptionDiscreteAverage, then).averageQuantity doubleValueForUnit:beat];
    expect(fabs(mean - 80) < 1e-6, @"by time", @(mean));
    expect(quantity(HKQuantityTypeIdentifierPaddleSportsSpeed).aggregationStyle == HKQuantityAggregationStyleCumulative, @"paddling, as documented", @0);
    deleteAll(quantity(HKQuantityTypeIdentifierHeartRate), nil, NULL);
    HKBiologicalSexObject *sex = [gStore biologicalSexWithError:NULL];
    expect(sex.biologicalSex == HKBiologicalSexMale, @"what a command said after --health", @(sex.biologicalSex));
  }];
}

// ---- A workout ----
- (void)startNow {
  HKWorkoutConfiguration *c = [HKWorkoutConfiguration new];
  c.activityType = HKWorkoutActivityTypeRunning;
  _session = [[HKWorkoutSession alloc] initWithHealthStore:gStore configuration:c error:NULL];
  _builder = _session.associatedWorkoutBuilder;
  _builder.delegate = self;
  _builder.dataSource = [[HKLiveWorkoutDataSource alloc] initWithHealthStore:gStore workoutConfiguration:c];
  NSDate *now = [NSDate date];
  [_session startActivityWithDate:now];
  [_builder beginCollectionWithStartDate:now completion:^(BOOL ok, NSError *error) { [self say:ok ? @"Running" : error.description]; }];
}
- (void)pauseNow {
  [_session pause];
  _said.text = @"Paused";
}
- (void)resumeNow {
  [_session resume];
  _said.text = @"Running again";
}
static int kcalOf(HKStatistics *s) { return (int)round([s.sumQuantity doubleValueForUnit:HKUnit.kilocalorieUnit]); }
- (void)finishNow {
  [_session stopActivityWithDate:nil];
  [_builder endCollectionWithEndDate:[NSDate date] completion:^(BOOL ok, NSError *error) {
    [self->_builder finishWorkoutWithCompletion:^(HKWorkout *w, NSError *problem) {
      [self->_session end];
      [self say:[NSString stringWithFormat:@"Saved %d kcal", kcalOf([w statisticsForType:quantity(HKQuantityTypeIdentifierActiveEnergyBurned)])]];
    }];
  }];
}
- (void)workoutBuilder:(HKLiveWorkoutBuilder *)builder didCollectDataOfTypes:(NSSet<HKSampleType *> *)types {
  int kcal = kcalOf([builder statisticsForType:quantity(HKQuantityTypeIdentifierActiveEnergyBurned)]);
  dispatch_async(dispatch_get_main_queue(), ^{ self->_live.text = [NSString stringWithFormat:@"%d kcal", kcal]; });
}
- (void)workoutBuilderDidCollectEvent:(HKLiveWorkoutBuilder *)builder {}

// ---- Over a restart ----
- (void)anchored:(HKQuantityType *)type from:(HKQueryAnchor *)from then:(void (^)(NSArray<HKQuantitySample *> *added, HKQueryAnchor *anchor))then {
  [gStore executeQuery:[[HKAnchoredObjectQuery alloc] initWithType:type predicate:nil anchor:from limit:HKObjectQueryNoLimit
                                                    resultsHandler:^(HKAnchoredObjectQuery *q, NSArray *added, NSArray *deleted, HKQueryAnchor *anchor, NSError *error) {
                                                      then(added, anchor);
                                                    }]];
}
- (void)remember:(HKQuantityType *)type as:(NSString *)name {
  await(^(void (^done)(void)) {
    [self anchored:type from:nil then:^(NSArray *added, HKQueryAnchor *anchor) {
      [NSUserDefaults.standardUserDefaults setObject:[NSKeyedArchiver archivedDataWithRootObject:anchor requiringSecureCoding:YES error:NULL] forKey:name];
      done();
    }];
  });
}
- (NSString *)since:(NSString *)name of:(HKQuantityType *)type {
  NSData *d = [NSUserDefaults.standardUserDefaults dataForKey:name];
  NSMutableArray *kcal = [NSMutableArray array];
  await(^(void (^done)(void)) {
    [self anchored:type from:[NSKeyedUnarchiver unarchivedObjectOfClass:[HKQueryAnchor class] fromData:d error:NULL] then:^(NSArray<HKQuantitySample *> *added, HKQueryAnchor *anchor) {
      for (HKQuantitySample *s in added) [kcal addObject:[NSString stringWithFormat:@"%.0f", [s.quantity doubleValueForUnit:HKUnit.kilocalorieUnit]]];
      done();
    }];
  });
  return kcal.count ? [kcal componentsJoinedByString:@" "] : @"nothing";
}
- (void)rememberNow {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    [self remember:quantity(HKQuantityTypeIdentifierActiveEnergyBurned) as:@"anchor"];
    [self say:@"Remembered"];
  });
}
- (void)newsNow {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    [self say:[NSString stringWithFormat:@"New: %@, plate %@", [self since:@"anchor" of:quantity(HKQuantityTypeIdentifierActiveEnergyBurned)],
                                         [self since:@"meal" of:quantity(HKQuantityTypeIdentifierDietaryEnergyConsumed)]]];
  });
}

- (void)watchNow {
  NSDate *today = [NSCalendar.currentCalendar startOfDayForDate:[NSDate date]];
  NSDateComponents *day = [NSDateComponents new];
  day.day = 1;
  HKStatisticsCollectionQuery *q = [[HKStatisticsCollectionQuery alloc] initWithQuantityType:quantity(HKQuantityTypeIdentifierStepCount) quantitySamplePredicate:nil
                                                                                     options:HKStatisticsOptionCumulativeSum anchorDate:today intervalComponents:day];
  _told = [NSMutableArray array];
  q.initialResultsHandler = ^(HKStatisticsCollectionQuery *q, HKStatisticsCollection *all, NSError *error) { [self say:@"Watching"]; };
  q.statisticsUpdateHandler = ^(HKStatisticsCollectionQuery *q, HKStatistics *one, HKStatisticsCollection *all, NSError *error) {
    dispatch_async(dispatch_get_main_queue(), ^{
      [self->_told addObject:[NSString stringWithFormat:@"%.0f: %.0f", [one.startDate timeIntervalSinceDate:today] / 86400, [one.sumQuantity doubleValueForUnit:HKUnit.countUnit]]];
      self->_said.text = [self->_told componentsJoinedByString:@", "];
    });
  };
  _updates = q;
  [gStore executeQuery:q];
}

// ---- Rights by type ----
- (void)askNow {
  NSSet *parts = [NSSet setWithArray:@[ quantity(S), quantity(D) ]];
  [gStore requestAuthorizationToShareTypes:parts readTypes:nil completion:^(BOOL ok, NSError *error) {
    NSError *problem = save(@[ pressure(140, 90, [NSDate date]) ]);
    [self say:problem ? problem.description : @"Pressure saved"];
  }];
}
- (void)deleteNow {
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSError *error;
    NSInteger n = deleteAll([HKObjectType correlationTypeForIdentifier:HKCorrelationTypeIdentifierBloodPressure], nil, &error);
    [self say:n < 0 ? [NSString stringWithFormat:@"Not deleted: %ld", (long)error.code] : [NSString stringWithFormat:@"Deleted %ld", (long)n]];
  });
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
  _window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  _window.rootViewController = [Diary new];
  [_window makeKeyAndVisible];
  return YES;
}
@end
int main(int argc, char *argv[]) {
  @autoreleasepool {
    return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class));
  }
}
