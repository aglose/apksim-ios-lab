#ifndef APX_CFHTTPMESSAGE_H
#define APX_CFHTTPMESSAGE_H
#include <CoreFoundation/CoreFoundation.h>
typedef struct CF_BRIDGED_MUTABLE_TYPE(id) __CFHTTPMessage *CFHTTPMessageRef;
CF_EXTERN_C_BEGIN
CF_IMPLICIT_BRIDGING_ENABLED
extern const CFStringRef kCFHTTPVersion1_0, kCFHTTPVersion1_1, kCFHTTPVersion2_0, kCFHTTPVersion3_0;
CFTypeID CFHTTPMessageGetTypeID(void);
CFHTTPMessageRef CFHTTPMessageCreateRequest(CFAllocatorRef alloc, CFStringRef requestMethod, CFURLRef url, CFStringRef httpVersion);
CFHTTPMessageRef CFHTTPMessageCreateResponse(CFAllocatorRef alloc, CFIndex statusCode, CFStringRef statusDescription, CFStringRef httpVersion);
CFHTTPMessageRef CFHTTPMessageCreateEmpty(CFAllocatorRef alloc, Boolean isRequest);
CFHTTPMessageRef CFHTTPMessageCreateCopy(CFAllocatorRef alloc, CFHTTPMessageRef message);
Boolean CFHTTPMessageIsRequest(CFHTTPMessageRef message);
CFStringRef CFHTTPMessageCopyVersion(CFHTTPMessageRef message);
CFDataRef CFHTTPMessageCopyBody(CFHTTPMessageRef message);
void CFHTTPMessageSetBody(CFHTTPMessageRef message, CFDataRef bodyData);
CFStringRef CFHTTPMessageCopyHeaderFieldValue(CFHTTPMessageRef message, CFStringRef headerField);
CFDictionaryRef CFHTTPMessageCopyAllHeaderFields(CFHTTPMessageRef message);
void CFHTTPMessageSetHeaderFieldValue(CFHTTPMessageRef message, CFStringRef headerField, CFStringRef value);
Boolean CFHTTPMessageAppendBytes(CFHTTPMessageRef message, const UInt8 *newBytes, CFIndex numBytes);
Boolean CFHTTPMessageIsHeaderComplete(CFHTTPMessageRef message);
CFDataRef CFHTTPMessageCopySerializedMessage(CFHTTPMessageRef message);
CFURLRef CFHTTPMessageCopyRequestURL(CFHTTPMessageRef request);
CFStringRef CFHTTPMessageCopyRequestMethod(CFHTTPMessageRef request);
CFIndex CFHTTPMessageGetResponseStatusCode(CFHTTPMessageRef response);
CFStringRef CFHTTPMessageCopyResponseStatusLine(CFHTTPMessageRef response);
CF_IMPLICIT_BRIDGING_DISABLED
CF_EXTERN_C_END
#endif
