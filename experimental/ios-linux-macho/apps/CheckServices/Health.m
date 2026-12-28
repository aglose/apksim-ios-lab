#import "Check.h"
#import <HealthKit/HealthKit.h>
#import <HealthKitUI/HealthKitUI.h>

static HKHealthStore *store;
static NSArray *samplesOf(HKSampleType *type) {
  __block NSArray *found;
  [store executeQuery:[[HKSampleQuery alloc] initWithSampleType:type predicate:nil limit:0 sortDescriptors:nil
                                                 resultsHandler:^(HKSampleQuery *q, NSArray *results, NSError *e) { found = results ?: @[]; }]];
  waits(^{ return (BOOL)(found != nil); });
  return found;
}
static BOOL saves(HKObject *object) {
  __block int done = 0;
  [store saveObject:object withCompletion:^(BOOL ok, NSError *e) { done = ok ? 1 : -1; if (e) NSLog(@"saving: %@", e); }];
  waits(^{ return (BOOL)(done != 0); });
  return done == 1;
}
static BOOL raises(void (^block)(void)) {
  @try { block(); } @catch (NSException *e) { return YES; }
  return NO;
}
#define Q(u, v) [HKQuantity quantityWithUnit:(u) doubleValue:(v)]

static void heartbeats(void) {
  NSDate *start = [NSDate dateWithTimeIntervalSinceNow:-60];
  HKHeartbeatSeriesBuilder *b = [[HKHeartbeatSeriesBuilder alloc] initWithHealthStore:store device:nil startDate:start];
  __block int added = 0, refused = 0;
  double at[] = {.5, 1.25, 3};
  for (int i = 0; i < 3; i++) [b addHeartbeatWithTimeIntervalSinceSeriesStartDate:at[i] precededByGap:i == 2 completion:^(BOOL ok, NSError *e) { added += ok; }];
  [b addHeartbeatWithTimeIntervalSinceSeriesStartDate:2 precededByGap:NO completion:^(BOOL ok, NSError *e) { refused = !ok && e; }];
  CHECK(waits(^{ return (BOOL)(added == 3 && refused); }));
  __block NSInteger bad = 0;
  [b addMetadata:@{@"key" : NSNull.null} completion:^(BOOL ok, NSError *e) { bad = ok ? -1 : e.code; }];  // or the whole series would be lost at its end
  CHECK(waits(^{ return (BOOL)(bad != 0); }) && bad == HKErrorInvalidArgument);
  __block HKHeartbeatSeriesSample *made;
  [b finishSeriesWithCompletion:^(HKHeartbeatSeriesSample *s, NSError *e) { made = s; }];
  NEED(waits(^{ return (BOOL)(made != nil); }));
  CHECK(made.count == 3);
  NEAR([made.endDate timeIntervalSinceDate:start], 3, .001);
  HKHeartbeatSeriesSample *kept = [samplesOf([HKSeriesType heartbeatSeriesType]) firstObject];
  SAME(kept.UUID, made.UUID);
  NSMutableArray *beats = [NSMutableArray array];
  __block BOOL over = NO;
  [store executeQuery:[[HKHeartbeatSeriesQuery alloc] initWithHeartbeatSeries:kept dataHandler:^(HKHeartbeatSeriesQuery *q, NSTimeInterval t, BOOL gap, BOOL done, NSError *e) {
    [beats addObject:@[ @(t), @(gap) ]];
    if (done) over = YES;
  }]];
  CHECK(waits(^{ return over; }));
  SAME(beats, (@[ @[ @.5, @NO ], @[ @1.25, @NO ], @[ @3, @YES ] ]));
}
static void electrocardiogram(void) {
  PLEASE(@"health ecg 75 %ld", (long)HKElectrocardiogramClassificationSinusRhythm);
  CHECK(waits(^{ return (BOOL)([samplesOf([HKObjectType electrocardiogramType]) count] == 1); }));
  HKElectrocardiogram *ecg = [samplesOf([HKObjectType electrocardiogramType]) firstObject];
  NEED([ecg isKindOfClass:[HKElectrocardiogram class]]);
  CHECK(ecg.classification == HKElectrocardiogramClassificationSinusRhythm);
  NEAR([ecg.averageHeartRate doubleValueForUnit:[HKUnit unitFromString:@"count/min"]], 75, 0);
  double hertz = [ecg.samplingFrequency doubleValueForUnit:[HKUnit hertzUnit]];
  NEAR(ecg.numberOfVoltageMeasurements, hertz * [ecg.endDate timeIntervalSinceDate:ecg.startDate], 1);
  __block NSInteger n = 0, peaks = 0;
  __block double last = 0, high = 0;
  __block BOOL over = NO, above = NO;
  [store executeQuery:[[HKElectrocardiogramQuery alloc] initWithElectrocardiogram:ecg
                                                                     dataHandler:^(HKElectrocardiogramQuery *q, HKElectrocardiogramVoltageMeasurement *m, BOOL done, NSError *e) {
    if (done) { over = YES; return; }
    double v = [[m quantityForLead:HKElectrocardiogramLeadAppleWatchSimilarToLeadI] doubleValueForUnit:[HKUnit voltUnit]];
    if (v > .0006 && !above) peaks++;
    above = v > .0006, high = MAX(high, v), last = m.timeSinceSampleStart, n++;
  }]];
  CHECK(waits(^{ return over; }));
  CHECK(n == ecg.numberOfVoltageMeasurements);
  NEAR(peaks, 37, 1);  // half a minute at 75
  NEAR(last, 30, .01);
  NEAR(high, .001, .0003);
}
static void moods(void) {
  NSDate *now = [NSDate date];
  SAME(HKStateOfMindValenceClassificationForValence(-1), @(HKStateOfMindValenceClassificationVeryUnpleasant));
  SAME(HKStateOfMindValenceClassificationForValence(0), @(HKStateOfMindValenceClassificationNeutral));
  SAME(HKStateOfMindValenceClassificationForValence(1), @(HKStateOfMindValenceClassificationVeryPleasant));
  SAME(HKStateOfMindValenceClassificationForValence(1.5), nil);
  HKStateOfMind *mood = [HKStateOfMind stateOfMindWithDate:now kind:HKStateOfMindKindDailyMood valence:.8 labels:@[ @(HKStateOfMindLabelHappy) ]
                                              associations:@[ @(HKStateOfMindAssociationFriends) ]];
  CHECK(saves(mood));
  HKStateOfMind *kept = [samplesOf([HKObjectType stateOfMindType]) firstObject];
  NEED([kept isKindOfClass:[HKStateOfMind class]]);
  CHECK(kept.kind == HKStateOfMindKindDailyMood);
  NEAR(kept.valence, .8, 0);
  SAME(kept.labels, @[ @(HKStateOfMindLabelHappy) ]);
  SAME(kept.associations, @[ @(HKStateOfMindAssociationFriends) ]);
  CHECK(kept.valenceClassification == HKStateOfMindValenceClassificationVeryPleasant);
  CHECK(raises(^{ [HKStateOfMind stateOfMindWithDate:now kind:HKStateOfMindKindDailyMood valence:2 labels:@[] associations:@[]]; }));
  CHECK(raises(^{ [HKStateOfMind stateOfMindWithDate:now kind:HKStateOfMindKindDailyMood valence:0 labels:@[ @999 ] associations:@[]]; }));

  HKGAD7Assessment *gad = [HKGAD7Assessment assessmentWithDate:now answers:@[ @1, @2, @3, @0, @1, @2, @1 ]];
  CHECK(gad.score == 10 && gad.risk == HKGAD7AssessmentRiskModerate);
  CHECK(raises(^{ [HKGAD7Assessment assessmentWithDate:now answers:@[ @1 ]]; }));
  HKPHQ9Assessment *phq = [HKPHQ9Assessment assessmentWithDate:now answers:@[ @3, @3, @3, @3, @3, @1, @0, @0, @(HKPHQ9AssessmentAnswerPreferNotToAnswer) ]];
  CHECK(phq.score == 16 && phq.risk == HKPHQ9AssessmentRiskModeratelySevere);
  CHECK(saves(gad) && saves(phq));
  HKPHQ9Assessment *back = [samplesOf([HKObjectType scoredAssessmentTypeForIdentifier:HKScoredAssessmentTypeIdentifierPHQ9]) firstObject];
  SAME(back.answers, phq.answers);
}
static void hearing(void) {
  HKUnit *hz = [HKUnit hertzUnit], *db = [HKUnit decibelHearingLevelUnit];
  NSError *error;
  SAME([HKAudiogramSensitivityPoint sensitivityPointWithFrequency:Q(db, 1) leftEarSensitivity:Q(db, 1) rightEarSensitivity:nil error:&error], nil);
  CHECK(error.code == HKErrorInvalidArgument);
  HKAudiogramSensitivityPoint *a = [HKAudiogramSensitivityPoint sensitivityPointWithFrequency:Q(hz, 1000) leftEarSensitivity:Q(db, 10) rightEarSensitivity:Q(db, 15) error:NULL];
  HKAudiogramSensitivityPointClampingRange *range = [HKAudiogramSensitivityPointClampingRange clampingRangeWithLowerBound:nil upperBound:@80 error:NULL];
  HKAudiogramSensitivityTest *test = [[HKAudiogramSensitivityTest alloc] initWithSensitivity:Q(db, 80) type:HKAudiogramConductionTypeAir masked:YES
                                                                                       side:HKAudiogramSensitivityTestSideRight clampingRange:range error:NULL];
  HKAudiogramSensitivityPoint *b = [HKAudiogramSensitivityPoint sensitivityPointWithFrequency:Q(hz, 500) tests:@[ test ] error:NULL];
  NSDate *now = [NSDate date];
  CHECK(saves([HKAudiogramSample audiogramSampleWithSensitivityPoints:@[ a, b ] startDate:now endDate:now metadata:nil]));
  HKAudiogramSample *kept = [samplesOf([HKObjectType audiogramSampleType]) firstObject];
  NEED(kept.sensitivityPoints.count == 2);
  HKAudiogramSensitivityPoint *low = kept.sensitivityPoints[0];
  NEAR([low.frequency doubleValueForUnit:hz], 500, 0);
  SAME(low.leftEarSensitivity, nil);
  NEAR([low.rightEarSensitivity doubleValueForUnit:db], 80, 0);
  CHECK(low.tests.firstObject.masked);
  NEAR([low.tests.firstObject.clampingRange.upperBound doubleValueForUnit:db], 80, 0);
  NEAR([kept.sensitivityPoints[1].leftEarSensitivity doubleValueForUnit:db], 10, 0);
}
static void eyes(void) {
  HKUnit *d = [HKUnit diopterUnit], *deg = [HKUnit degreeAngleUnit], *pd = [HKUnit prismDiopterUnit], *mm = [HKUnit unitFromString:@"mm"];
  HKVisionPrism *up = [[HKVisionPrism alloc] initWithAmount:Q(pd, 2) angle:Q(deg, 90) eye:HKVisionEyeRight];
  CHECK(up.verticalBase == HKPrismBaseUp && up.horizontalBase == HKPrismBaseNone);
  NEAR([up.verticalAmount doubleValueForUnit:pd], 2, 1e-9);
  HKVisionPrism *in = [[HKVisionPrism alloc] initWithVerticalAmount:Q(pd, 3) verticalBase:HKPrismBaseDown horizontalAmount:Q(pd, 4) horizontalBase:HKPrismBaseIn eye:HKVisionEyeLeft];
  NEAR([in.amount doubleValueForUnit:pd], 5, 1e-9);
  NEAR([in.angle doubleValueForUnit:deg], 180 + atan2(3, 4) * 180 / M_PI, 1e-6);
  HKGlassesLensSpecification *right = [[HKGlassesLensSpecification alloc] initWithSphere:Q(d, -1.25) cylinder:Q(d, .5) axis:Q(deg, 90) addPower:nil vertexDistance:Q(mm, 12)
                                                                                  prism:up farPupillaryDistance:Q(mm, 31) nearPupillaryDistance:nil];
  CHECK(raises(^{ (void)[[HKGlassesLensSpecification alloc] initWithSphere:Q(mm, 1) cylinder:nil axis:nil addPower:nil vertexDistance:nil prism:nil
                                                       farPupillaryDistance:nil nearPupillaryDistance:nil]; }));
  NSDate *now = [NSDate date], *later = [now dateByAddingTimeInterval:86400];
  HKGlassesPrescription *glasses = [HKGlassesPrescription prescriptionWithRightEyeSpecification:right leftEyeSpecification:nil dateIssued:now expirationDate:later
                                                                                        device:nil metadata:nil];
  HKContactsLensSpecification *lens = [[HKContactsLensSpecification alloc] initWithSphere:Q(d, -2) cylinder:nil axis:nil addPower:nil baseCurve:Q(mm, 8.6) diameter:Q(mm, 14.2)];
  HKContactsPrescription *contacts = [HKContactsPrescription prescriptionWithRightEyeSpecification:nil leftEyeSpecification:lens brand:@"Clear"
                                                                                        dateIssued:[now dateByAddingTimeInterval:1] expirationDate:nil device:nil metadata:nil];
  CHECK(saves(glasses) && saves(contacts));
  NSArray<HKVisionPrescription *> *all = samplesOf([HKObjectType visionPrescriptionType]);
  NEED(all.count == 2);
  HKGlassesPrescription *g = (id)([all[0] isKindOfClass:[HKGlassesPrescription class]] ? all[0] : all[1]);
  HKContactsPrescription *c = (id)(g == all[0] ? all[1] : all[0]);
  CHECK(g.prescriptionType == HKVisionPrescriptionTypeGlasses && c.prescriptionType == HKVisionPrescriptionTypeContacts);
  NEAR([g.rightEye.sphere doubleValueForUnit:d], -1.25, 0);
  NEAR([g.rightEye.prism.amount doubleValueForUnit:pd], 2, 1e-9);
  NEAR([g.expirationDate timeIntervalSinceDate:later], 0, .001);
  SAME(g.leftEye, nil);
  SAME(c.brand, @"Clear");
  NEAR([c.leftEye.diameter doubleValueForUnit:mm], 14.2, 1e-9);
  NSData *data = [NSKeyedArchiver archivedDataWithRootObject:right requiringSecureCoding:YES error:NULL];
  SAME([NSKeyedUnarchiver unarchivedObjectOfClass:[HKGlassesLensSpecification class] fromData:data error:NULL], right);
}
static BOOL colored(UIView *view, CGPoint at, int channel) {  // whether that one is much brighter than half
  uint8_t p[4] = {0};
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef c = CGBitmapContextCreate(p, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  CGContextTranslateCTM(c, -at.x, -at.y);
  [view.layer renderInContext:c];
  CGContextRelease(c);
  return p[channel] > 200;
}
static void rings(void) {
  HKActivitySummary *day = [HKActivitySummary new];
  day.activeEnergyBurned = Q([HKUnit kilocalorieUnit], 200), day.activeEnergyBurnedGoal = Q([HKUnit kilocalorieUnit], 400);
  day.appleExerciseTime = Q([HKUnit minuteUnit], 60), day.appleExerciseTimeGoal = Q([HKUnit minuteUnit], 30);
  day.appleStandHours = Q([HKUnit countUnit], 0), day.appleStandHoursGoal = Q([HKUnit countUnit], 12);
  HKActivityRingView *view = [[HKActivityRingView alloc] initWithFrame:CGRectMake(0, 0, 200, 200)];
  view.activitySummary = day;
  [view layoutIfNeeded];
  SAME(view.activitySummary, day);
  CHECK(colored(view, CGPointMake(188, 100), 0));   // half of the outer ring: the right side
  CHECK(!colored(view, CGPointMake(12, 100), 0));
  CHECK(colored(view, CGPointMake(163, 100), 1));   // all of the middle one
  CHECK(colored(view, CGPointMake(37, 100), 1));
  CHECK(!colored(view, CGPointMake(138, 100), 2));  // and none of the inner one
  NSKeyedArchiver *archive = [[NSKeyedArchiver alloc] initRequiringSecureCoding:NO];
  [view encodeWithCoder:archive];
  HKActivityRingView *unpacked = [[HKActivityRingView alloc] initWithCoder:[[NSKeyedUnarchiver alloc] initForReadingFromData:archive.encodedData error:NULL]];
  unpacked.frame = view.frame;
  unpacked.activitySummary = day;
  [unpacked layoutIfNeeded];
  CHECK(colored(unpacked, CGPointMake(188, 100), 0));
}
void checkHealth(void) {
  store = [HKHealthStore new];
  __block BOOL asked = NO;
  NSSet *types = [NSSet setWithArray:@[ [HKSeriesType heartbeatSeriesType], [HKObjectType stateOfMindType], [HKObjectType audiogramSampleType],
                                        [HKObjectType scoredAssessmentTypeForIdentifier:HKScoredAssessmentTypeIdentifierGAD7],
                                        [HKObjectType scoredAssessmentTypeForIdentifier:HKScoredAssessmentTypeIdentifierPHQ9] ]];
  [store requestAuthorizationToShareTypes:types readTypes:[types setByAddingObject:[HKObjectType electrocardiogramType]] completion:^(BOOL ok, NSError *e) { asked = YES; }];
  NEED(waits(^{ return asked; }));
  heartbeats();
  electrocardiogram();
  moods();
  hearing();
  eyes();
  rings();
}
