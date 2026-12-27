#import <BackgroundTasks/BackgroundTasks.h>
#import "ApxSystem_Private.h"

NSErrorDomain const BGTaskSchedulerErrorDomain = @"BGTaskSchedulerErrorDomain";
@implementation BGTaskRequest
- (instancetype)initWithIdentifier:(NSString *)identifier {
  if ((self = [super init])) _identifier = [identifier copy];
  return self;
}
@end
@implementation BGAppRefreshTaskRequest @end
@implementation BGProcessingTaskRequest @end
@implementation BGHealthResearchTaskRequest @end
@implementation BGContinuedProcessingTaskRequest
- (instancetype)initWithIdentifier:(NSString *)identifier title:(NSString *)title subtitle:(NSString *)subtitle {
  if ((self = [super initWithIdentifier:identifier])) { _title = [title copy]; _subtitle = [subtitle copy]; }
  return self;
}
@end
@implementation BGTask
- (void)setTaskCompletedWithSuccess:(BOOL)success { apx_gap("BackgroundTasks: no background scheduler"); }
@end
@implementation BGAppRefreshTask @end
@implementation BGProcessingTask @end
@implementation BGHealthResearchTask @end
@implementation BGContinuedProcessingTask @end
@implementation BGTaskScheduler
+ (instancetype)sharedScheduler {
  static BGTaskScheduler *scheduler;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ scheduler = [self new]; });
  return scheduler;
}
- (BOOL)registerForTaskWithIdentifier:(NSString *)identifier usingQueue:(dispatch_queue_t)queue launchHandler:(void (^)(BGTask *))handler {
  apx_gap("BackgroundTasks: no background scheduler");
  return NO;
}
- (BOOL)submitTaskRequest:(BGTaskRequest *)taskRequest error:(NSError **)error {
  apx_gap("BackgroundTasks: no background scheduler");
  if (error) *error = [NSError errorWithDomain:BGTaskSchedulerErrorDomain code:BGTaskSchedulerErrorCodeUnavailable userInfo:nil];
  return NO;
}
- (void)getPendingTaskRequestsWithCompletionHandler:(void (^)(NSArray<BGTaskRequest *> *))handler {
  ApxOnMain(^{ handler(@[]); });
}
- (void)cancelTaskRequestWithIdentifier:(NSString *)identifier {}
- (void)cancelAllTaskRequests {}
@end
