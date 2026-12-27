#import <XCTest/XCTest.h>

@interface XCTestRun ()
@property(nonatomic, readonly) NSArray<XCTIssue *> *_apxIssues;
@property(nonatomic, copy) NSString *_apxSkip;
@end
NSString *ApxTestMethod(SEL selector);
BOOL ApxWriteJUnit(XCTestSuite *suite, NSString *path);
void ApxTestEvent(SEL event, id value);
