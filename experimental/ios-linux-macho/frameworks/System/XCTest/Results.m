#import "XCTestPrivate.h"
#include <stdio.h>

@implementation XCTSourceCodeLocation
- (instancetype)initWithFilePath:(NSString *)path lineNumber:(NSInteger)line {
  return [self initWithFileURL:[NSURL fileURLWithPath:path] lineNumber:line];
}
- (instancetype)initWithFileURL:(NSURL *)url lineNumber:(NSInteger)line {
  if ((self = [super init])) { _fileURL = [url copy]; _lineNumber = line; }
  return self;
}
@end

@implementation XCTSourceCodeContext
- (instancetype)initWithLocation:(XCTSourceCodeLocation *)location {
  if ((self = [super init])) _location = location;
  return self;
}
@end

@implementation XCTIssue
- (instancetype)initWithType:(XCTIssueType)type compactDescription:(NSString *)description {
  return [self initWithType:type compactDescription:description detailedDescription:nil
          sourceCodeContext:[XCTSourceCodeContext new] associatedError:nil attachments:@[]];
}
- (instancetype)initWithType:(XCTIssueType)type compactDescription:(NSString *)description detailedDescription:(NSString *)details
           sourceCodeContext:(XCTSourceCodeContext *)context associatedError:(NSError *)error attachments:(NSArray *)attachments {
  if ((self = [super init])) {
    _type = type;
    _compactDescription = [description copy];
    _detailedDescription = [details copy];
    _sourceCodeContext = context;
    _associatedError = error;
    _attachments = [attachments copy];
  }
  return self;
}
@end

@implementation XCTAttachment {
  NSData *_data;
}
+ (instancetype)attachmentWithData:(NSData *)data uniformTypeIdentifier:(NSString *)identifier {
  XCTAttachment *item = [self new];
  item->_data = [data copy];
  item->_uniformTypeIdentifier = [identifier copy];
  return item;
}
+ (instancetype)attachmentWithString:(NSString *)string {
  return [self attachmentWithData:[string dataUsingEncoding:NSUTF8StringEncoding] uniformTypeIdentifier:@"public.plain-text"];
}
@end

@interface XCTestObservationCenter ()
- (NSArray *)_apxObservers;
@end
@implementation XCTestObservationCenter {
  NSMutableArray *_observers;
}
+ (XCTestObservationCenter *)sharedTestObservationCenter {
  static XCTestObservationCenter *center;
  @synchronized(self) { if (!center) center = [self new]; }
  return center;
}
- (instancetype)init {
  if ((self = [super init])) _observers = [NSMutableArray array];
  return self;
}
- (void)addTestObserver:(id<XCTestObservation>)observer {
  @synchronized(self) { if (![_observers containsObject:observer]) [_observers addObject:observer]; }
}
- (void)removeTestObserver:(id<XCTestObservation>)observer {
  @synchronized(self) { [_observers removeObjectIdenticalTo:observer]; }
}
- (NSArray *)_apxObservers { @synchronized(self) { return [_observers copy]; } }
@end

void ApxTestEvent(SEL event, id value) {
  for (id<XCTestObservation> o in [XCTestObservationCenter.sharedTestObservationCenter _apxObservers])
    if ([o respondsToSelector:event]) ((void (*)(id, SEL, id))[(NSObject *)o methodForSelector:event])(o, event, value);
}

static BOOL unexpected(XCTIssue *issue) {
  return issue.type == XCTIssueTypeUncaughtException || issue.type == XCTIssueTypeThrownError || issue.type == XCTIssueTypeSystem;
}

@implementation XCTestRun {
  __weak XCTest *_owner;  // the test keeps its latest run
  NSMutableArray<XCTIssue *> *_issues;
  double _begin;
}
+ (instancetype)testRunWithTest:(XCTest *)test { return [[self alloc] initWithTest:test]; }
- (instancetype)initWithTest:(XCTest *)test {
  if ((self = [super init])) { _owner = test; _issues = [NSMutableArray array]; }
  return self;
}
- (XCTest *)test { return _owner; }
- (NSArray *)_apxIssues { @synchronized(self) { return [_issues copy]; } }
- (void)start {
  _startDate = [NSDate date];
  _begin = NSProcessInfo.processInfo.systemUptime;
}
- (void)stop {
  _stopDate = [NSDate date];
  _totalDuration = NSProcessInfo.processInfo.systemUptime - _begin;
}
- (NSTimeInterval)testDuration { return _totalDuration; }
- (NSUInteger)testCaseCount { return self.test.testCaseCount; }
- (NSUInteger)executionCount { return _stopDate ? 1 : 0; }
- (NSUInteger)skipCount { return self._apxSkip && !self.totalFailureCount ? 1 : 0; }
- (NSUInteger)totalFailureCount { return self.failureCount + self.unexpectedExceptionCount; }
- (BOOL)hasSucceeded { return _stopDate && !self.totalFailureCount; }
- (BOOL)hasBeenSkipped { return self.skipCount && self.skipCount == self.executionCount; }
- (void)recordFailureWithDescription:(NSString *)text inFile:(NSString *)file atLine:(NSInteger)line expected:(BOOL)expected {
  XCTSourceCodeLocation *location = file ? [[XCTSourceCodeLocation alloc] initWithFilePath:file lineNumber:line] : nil;
  [self recordIssue:[[XCTIssue alloc] initWithType:expected ? XCTIssueTypeAssertionFailure : XCTIssueTypeUncaughtException
      compactDescription:text detailedDescription:nil sourceCodeContext:[[XCTSourceCodeContext alloc] initWithLocation:location]
      associatedError:nil attachments:@[]]];
}
- (void)recordIssue:(XCTIssue *)issue {
  @synchronized(self) {
    [_issues addObject:issue];
    if (unexpected(issue)) _unexpectedExceptionCount++; else _failureCount++;
  }
  XCTSourceCodeLocation *where = issue.sourceCodeContext.location;
  NSString *file = where.fileURL.path, *text = issue.compactDescription;
  XCTest *test = self.test;
  if (file) printf("%s:%ld: ", file.UTF8String, (long)where.lineNumber);
  printf("error: %s : %s\n", test.name.UTF8String, text.UTF8String);
  for (id<XCTestObservation> o in [XCTestObservationCenter.sharedTestObservationCenter _apxObservers]) {
    if ([test isKindOfClass:XCTestCase.class]) {
      if ([o respondsToSelector:@selector(testCase:didRecordIssue:)]) [o testCase:(XCTestCase *)test didRecordIssue:issue];
      else if ([o respondsToSelector:@selector(testCase:didFailWithDescription:inFile:atLine:)])
        [o testCase:(XCTestCase *)test didFailWithDescription:text inFile:file atLine:where.lineNumber];
    } else if ([test isKindOfClass:XCTestSuite.class]) {
      if ([o respondsToSelector:@selector(testSuite:didRecordIssue:)]) [o testSuite:(XCTestSuite *)test didRecordIssue:issue];
      else if ([o respondsToSelector:@selector(testSuite:didFailWithDescription:inFile:atLine:)])
        [o testSuite:(XCTestSuite *)test didFailWithDescription:text inFile:file atLine:where.lineNumber];
    }
  }
}
@end

@implementation XCTestCaseRun
@end

@implementation XCTestSuiteRun {
  NSMutableArray<XCTestRun *> *_runs;
}
- (instancetype)initWithTest:(XCTest *)test {
  if ((self = [super initWithTest:test])) _runs = [NSMutableArray array];
  return self;
}
- (void)addTestRun:(XCTestRun *)run { [_runs addObject:run]; }
- (NSArray *)testRuns { return [_runs copy]; }
- (NSUInteger)executionCount { NSUInteger n = 0; for (XCTestRun *r in _runs) n += r.executionCount; return n; }
- (NSUInteger)skipCount { NSUInteger n = 0; for (XCTestRun *r in _runs) n += r.skipCount; return n; }
- (NSUInteger)failureCount { NSUInteger n = super.failureCount; for (XCTestRun *r in _runs) n += r.failureCount; return n; }
- (NSUInteger)unexpectedExceptionCount {
  NSUInteger n = super.unexpectedExceptionCount;
  for (XCTestRun *r in _runs) n += r.unexpectedExceptionCount;
  return n;
}
- (NSTimeInterval)testDuration { double t = 0; for (XCTestRun *r in _runs) t += r.testDuration; return t; }
@end

// Escape attribute values, including line breaks. XML 1.0 excludes unpaired surrogates and most controls.
static NSString *xml(NSString *value) {
  NSMutableString *out = [NSMutableString string];
  NSUInteger begin = 0, length = value.length;
  for (NSUInteger i = 0; i < length; i++) {
    unichar c = [value characterAtIndex:i];
    NSString *replacement = nil;
    switch (c) {
      case '&': replacement = @"&amp;"; break;
      case '<': replacement = @"&lt;"; break;
      case '>': replacement = @"&gt;"; break;
      case '"': replacement = @"&quot;"; break;
      case '\'': replacement = @"&apos;"; break;
      case '\n': replacement = @"&#10;"; break;
      case '\r': replacement = @"&#13;"; break;
      case '\t': replacement = @"&#9;"; break;
      default:
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < length) {
          unichar low = [value characterAtIndex:i + 1];
          if (low >= 0xdc00 && low <= 0xdfff) { i++; continue; }
        }
        if (c < 32 || (c >= 0xd800 && c <= 0xdfff) || c >= 0xfffe) replacement = @"\uFFFD";
    }
    if (replacement) {
      [out appendString:[value substringWithRange:NSMakeRange(begin, i - begin)]];
      [out appendString:replacement];
      begin = i + 1;
    }
  }
  if (begin < length) [out appendString:[value substringFromIndex:begin]];
  return out;
}

// JUnit counts failed cases once even when several assertions in the same method failed.
typedef struct { unsigned tests, failures, errors, skipped; } Counts;
static void report(NSMutableString *out, XCTest *test, Counts *counts) {
  XCTestRun *run = test.testRun;
  if (!run) return;  // the class setup failed before this test could start
  BOOL suite = [test isKindOfClass:XCTestSuite.class];
  if (suite) {
    for (XCTest *child in [(XCTestSuite *)test tests]) report(out, child, counts);
    if (!run._apxIssues.count && !run._apxSkip) return;
  }
  NSString *name = suite ? @"class fixtures" : ApxTestMethod([(XCTestCase *)test invocation].selector);
  NSString *cls = suite ? test.name : NSStringFromClass(test.class);
  [out appendFormat:@"  <testcase classname=\"%@\" name=\"%@\" time=\"%.6f\">", xml(cls), xml(name), run.testDuration];
  counts->tests++;
  BOOL error = NO;
  for (XCTIssue *issue in run._apxIssues) {
    NSString *tag = unexpected(issue) ? @"error" : @"failure";
    error |= unexpected(issue);
    XCTSourceCodeLocation *loc = issue.sourceCodeContext.location;
    [out appendFormat:@"<%@ message=\"%@\">", tag, xml(issue.compactDescription)];
    if (loc) [out appendFormat:@"%@:%ld: ", xml(loc.fileURL.path), (long)loc.lineNumber];
    [out appendFormat:@"%@</%@>", xml(issue.detailedDescription ?: issue.compactDescription), tag];
  }
  if (error) counts->errors++;
  else if (run._apxIssues.count) counts->failures++;
  else if (run._apxSkip) {
    counts->skipped++;
    [out appendFormat:@"<skipped message=\"%@\"/>", xml(run._apxSkip)];
  }
  [out appendString:@"</testcase>\n"];
}
BOOL ApxWriteJUnit(XCTestSuite *suite, NSString *path) {
  Counts counts = {0};
  NSMutableString *cases = [NSMutableString string];
  report(cases, suite, &counts);
  NSString *text = [NSString stringWithFormat:@"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      "<testsuite name=\"%@\" tests=\"%u\" failures=\"%u\" errors=\"%u\" skipped=\"%u\" time=\"%.6f\">\n%@</testsuite>\n",
      xml(suite.name), counts.tests, counts.failures, counts.errors, counts.skipped, suite.testRun.totalDuration, cases];
  NSError *error = nil;
  if ([text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error]) return YES;
  fprintf(stderr, "XCTest: cannot write %s: %s\n", path.UTF8String, error.localizedDescription.UTF8String);
  return NO;
}
