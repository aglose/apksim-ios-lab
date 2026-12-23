// What CFNetwork and Security have beside HTTP and is not there: Bonjour, port mappings and SecureTransport. Whoever asks gets a failure that
// the caller has to expect anyway.
#import <CFNetwork/CFNetwork.h>
#import <Foundation/Foundation.h>
#import <Security/SecureTransport.h>
#include "apx.h"
#include <dns_sd.h>

CFNetServiceRef CFNetServiceCreate(CFAllocatorRef a, CFStringRef domain, CFStringRef type, CFStringRef name, SInt32 port) {
  apx_gap("CFNetServiceCreate: Bonjour");
  return NULL;
}
CFNetServiceRef CFNetServiceCreateCopy(CFAllocatorRef a, CFNetServiceRef s) { return NULL; }
CFStringRef CFNetServiceGetDomain(CFNetServiceRef s) { return NULL; }
CFStringRef CFNetServiceGetType(CFNetServiceRef s) { return NULL; }
CFStringRef CFNetServiceGetName(CFNetServiceRef s) { return NULL; }
CFStringRef CFNetServiceGetTargetHost(CFNetServiceRef s) { return NULL; }
SInt32 CFNetServiceGetPortNumber(CFNetServiceRef s) { return -1; }
CFDataRef CFNetServiceCreateTXTDataWithDictionary(CFAllocatorRef a, CFDictionaryRef pairs) {  // RFC 6763: a length, then name=value
  NSMutableData *out = [NSMutableData data];
  __block BOOL ok = YES;
  [(__bridge NSDictionary *)pairs enumerateKeysAndObjectsUsingBlock:^(NSString *name, id value, BOOL *stop) {
    NSMutableData *one = [[[name stringByAppendingString:@"="] dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    [one appendData:[value isKindOfClass:NSData.class] ? value : [value dataUsingEncoding:NSUTF8StringEncoding]];
    uint8_t n = (uint8_t)one.length;
    ok &= one.length < 256;
    [out appendBytes:&n length:1];
    [out appendData:one];
  }];
  return ok ? CFBridgingRetain(out) : NULL;
}
Boolean CFNetServiceSetTXTData(CFNetServiceRef s, CFDataRef data) { return false; }
Boolean CFNetServiceRegisterWithOptions(CFNetServiceRef s, CFOptionFlags options, CFStreamError *error) { return false; }
Boolean CFNetServiceResolveWithTimeout(CFNetServiceRef s, CFTimeInterval timeout, CFStreamError *error) { return false; }
void CFNetServiceCancel(CFNetServiceRef s) {}
Boolean CFNetServiceSetClient(CFNetServiceRef s, CFNetServiceClientCallBack callback, CFNetServiceClientContext *context) { return false; }
void CFNetServiceScheduleWithRunLoop(CFNetServiceRef s, CFRunLoopRef loop, CFStringRef mode) {}
void CFNetServiceUnscheduleFromRunLoop(CFNetServiceRef s, CFRunLoopRef loop, CFStringRef mode) {}

DNSServiceErrorType DNSServiceNATPortMappingCreate(DNSServiceRef *service, DNSServiceFlags flags, uint32_t interface, DNSServiceProtocol protocol,
                                                   uint16_t inside, uint16_t outside, uint32_t ttl, DNSServiceNATPortMappingReply callback, void *context) {
  apx_gap("DNSServiceNATPortMappingCreate: port mappings");
  return kDNSServiceErr_Unsupported;
}
int DNSServiceRefSockFD(DNSServiceRef s) { return -1; }
DNSServiceErrorType DNSServiceProcessResult(DNSServiceRef s) { return kDNSServiceErr_BadReference; }
void DNSServiceRefDeallocate(DNSServiceRef s) {}

CFTypeID SSLContextGetTypeID(void) { return 0x5353; }
SSLContextRef SSLCreateContext(CFAllocatorRef a, SSLProtocolSide side, SSLConnectionType type) {
  apx_gap("SSLCreateContext: SecureTransport");
  return NULL;
}
OSStatus SSLSetIOFuncs(SSLContextRef c, SSLReadFunc read, SSLWriteFunc write) { return errSecParam; }
OSStatus SSLSetConnection(SSLContextRef c, SSLConnectionRef connection) { return errSecParam; }
OSStatus SSLSetSessionOption(SSLContextRef c, SSLSessionOption option, Boolean value) { return errSecParam; }
OSStatus SSLSetPeerDomainName(SSLContextRef c, const char *name, size_t length) { return errSecParam; }
OSStatus SSLSetCertificate(SSLContextRef c, CFArrayRef certificates) { return errSecParam; }
OSStatus SSLSetPeerID(SSLContextRef c, const void *peer, size_t length) { return errSecParam; }
OSStatus SSLSetProtocolVersionMin(SSLContextRef c, SSLProtocol version) { return errSecParam; }
OSStatus SSLSetProtocolVersionMax(SSLContextRef c, SSLProtocol version) { return errSecParam; }
OSStatus SSLSetEnabledCiphers(SSLContextRef c, const SSLCipherSuite *ciphers, size_t n) { return errSecParam; }
OSStatus SSLSetALPNProtocols(SSLContextRef c, CFArrayRef protocols) { return errSecParam; }
OSStatus SSLHandshake(SSLContextRef c) { return errSecParam; }
OSStatus SSLWrite(SSLContextRef c, const void *data, size_t n, size_t *done) { return errSecParam; }
OSStatus SSLRead(SSLContextRef c, void *data, size_t n, size_t *done) { return errSecParam; }
OSStatus SSLGetBufferedReadSize(SSLContextRef c, size_t *size) { return errSecParam; }
OSStatus SSLCopyPeerTrust(SSLContextRef c, SecTrustRef *trust) { return errSecParam; }
OSStatus SSLClose(SSLContextRef c) { return errSecParam; }
