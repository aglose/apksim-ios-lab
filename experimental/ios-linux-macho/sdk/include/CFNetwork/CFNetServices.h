#ifndef APX_CFNETSERVICES_H
#define APX_CFNETSERVICES_H
#include <CoreFoundation/CoreFoundation.h>
// Bonjour is not there: no service is made, and the runner reports a gap.
typedef struct CF_BRIDGED_MUTABLE_TYPE(id) __CFNetService *CFNetServiceRef;
typedef struct {
  CFIndex version;
  void *info;
  const void *(*retain)(const void *info);
  void (*release)(const void *info);
  CFStringRef (*copyDescription)(const void *info);
} CFNetServiceClientContext;
typedef void (*CFNetServiceClientCallBack)(CFNetServiceRef theService, CFStreamError *error, void *info);
typedef CF_ENUM(int, CFNetServicesError) {
  kCFNetServicesErrorUnknown = -72000, kCFNetServicesErrorCollision = -72001, kCFNetServicesErrorNotFound = -72002, kCFNetServicesErrorInProgress = -72003,
  kCFNetServicesErrorBadArgument = -72004, kCFNetServicesErrorCancel = -72005, kCFNetServicesErrorInvalid = -72006, kCFNetServicesErrorTimeout = -72007,
  kCFNetServicesErrorMissingRequiredConfiguration = -72008
};
typedef CF_OPTIONS(CFOptionFlags, CFNetServiceRegisterFlags) { kCFNetServiceFlagNoAutoRename = 1 };
CF_EXTERN_C_BEGIN
CF_IMPLICIT_BRIDGING_ENABLED
CFNetServiceRef CFNetServiceCreate(CFAllocatorRef alloc, CFStringRef domain, CFStringRef serviceType, CFStringRef name, SInt32 port);
CFNetServiceRef CFNetServiceCreateCopy(CFAllocatorRef alloc, CFNetServiceRef service);
CFStringRef CFNetServiceGetDomain(CFNetServiceRef theService);
CFStringRef CFNetServiceGetType(CFNetServiceRef theService);
CFStringRef CFNetServiceGetName(CFNetServiceRef theService);
CFStringRef CFNetServiceGetTargetHost(CFNetServiceRef theService);
SInt32 CFNetServiceGetPortNumber(CFNetServiceRef theService);
CFDataRef CFNetServiceCreateTXTDataWithDictionary(CFAllocatorRef alloc, CFDictionaryRef keyValuePairs);
Boolean CFNetServiceSetTXTData(CFNetServiceRef theService, CFDataRef txtRecord);
Boolean CFNetServiceRegisterWithOptions(CFNetServiceRef theService, CFOptionFlags options, CFStreamError *error);
Boolean CFNetServiceResolveWithTimeout(CFNetServiceRef theService, CFTimeInterval timeout, CFStreamError *error);
void CFNetServiceCancel(CFNetServiceRef theService);
Boolean CFNetServiceSetClient(CFNetServiceRef theService, CFNetServiceClientCallBack clientCB, CFNetServiceClientContext *clientContext);
void CFNetServiceScheduleWithRunLoop(CFNetServiceRef theService, CFRunLoopRef runLoop, CFStringRef runLoopMode);
void CFNetServiceUnscheduleFromRunLoop(CFNetServiceRef theService, CFRunLoopRef runLoop, CFStringRef runLoopMode);
CF_IMPLICIT_BRIDGING_DISABLED
CF_EXTERN_C_END
#endif
