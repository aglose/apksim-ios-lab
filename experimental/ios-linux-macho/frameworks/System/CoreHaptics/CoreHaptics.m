#import <CoreHaptics/CoreHaptics.h>
#include "apx.h"

// Public constant values from a small Xcode program.
CHHapticEventParameterID const CHHapticEventParameterIDHapticIntensity = @"HapticIntensity";
CHHapticEventParameterID const CHHapticEventParameterIDHapticSharpness = @"HapticSharpness";
CHHapticEventType const CHHapticEventTypeHapticContinuous = @"HapticContinuous";
CHHapticDynamicParameterID const CHHapticDynamicParameterIDHapticIntensityControl = @"HapticIntensityControl";
CHHapticEventType const CHHapticEventTypeHapticTransient = @"HapticTransient";

NSErrorDomain const CoreHapticsErrorDomain = @"com.apple.CoreHaptics";

@interface __APXHapticCapability : NSObject <CHHapticDeviceCapability>
@end
@implementation __APXHapticCapability
- (BOOL)supportsHaptics { return NO; }
- (BOOL)supportsAudio { return NO; }
@end

static NSError *unavailable(void) {
  apx_gap("CoreHaptics: no haptic engine");
  return [NSError errorWithDomain:CoreHapticsErrorDomain code:CHHapticErrorCodeNotSupported
                         userInfo:@{NSLocalizedDescriptionKey: @"This device does not support haptics."}];
}
@implementation CHHapticEngine
+ (id<CHHapticDeviceCapability>)capabilitiesForHardware { return [__APXHapticCapability new]; }
- (instancetype)init { return [self initAndReturnError:NULL]; }
- (instancetype)initAndReturnError:(NSError **)error {
  NSError *e = unavailable();
  if (error) *error = e;
  return nil;
}
- (instancetype)initWithAudioSession:(AVAudioSession *)session error:(NSError **)error {
  return [self initAndReturnError:error];
}
- (BOOL)startAndReturnError:(NSError **)error {
  NSError *e = unavailable();
  if (error) *error = e;
  return NO;
}
- (void)startWithCompletionHandler:(void (^)(NSError *))completion {
  NSError *e = unavailable();
  if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(e); });
}
- (void)stopWithCompletionHandler:(void (^)(NSError *))completion {
  if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
}
@end

@implementation CHHapticEventParameter
- (instancetype)initWithParameterID:(CHHapticEventParameterID)parameterID value:(float)value {
  if ((self = [super init])) {
    _parameterID = [parameterID copy];
    _value = value;
  }
  return self;
}
@end
@implementation CHHapticDynamicParameter
- (instancetype)initWithParameterID:(CHHapticDynamicParameterID)parameterID value:(float)value relativeTime:(NSTimeInterval)time {
  if ((self = [super init])) {
    _parameterID = [parameterID copy];
    _value = value;
    _relativeTime = time;
  }
  return self;
}
@end
@implementation CHHapticEvent
- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray *)parameters relativeTime:(NSTimeInterval)time {
  return [self initWithEventType:type parameters:parameters relativeTime:time duration:0];
}
- (instancetype)initWithEventType:(CHHapticEventType)type parameters:(NSArray *)parameters
                     relativeTime:(NSTimeInterval)time duration:(NSTimeInterval)duration {
  if ((self = [super init])) {
    _type = [type copy];
    _eventParameters = [parameters copy];
    _relativeTime = time;
    _duration = duration;
  }
  return self;
}
@end
@implementation CHHapticPattern
- (instancetype)initWithEvents:(NSArray *)events parameters:(NSArray *)parameters error:(NSError **)error {
  if ((self = [super init])) {
    // No player. Only the end time of the last event is observable here.
    for (CHHapticEvent *event in events) _duration = MAX(_duration, event.relativeTime + event.duration);
    for (CHHapticDynamicParameter *p in parameters) _duration = MAX(_duration, p.relativeTime);
  }
  return self;
}
@end
