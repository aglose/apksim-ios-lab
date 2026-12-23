// NSNetService and its browser without Bonjour: nothing is published or found, and the delegate hears of it.
#import "Net_Private.h"
#import <CFNetwork/CFNetwork.h>

NSString *const NSNetServicesErrorCode = @"NSNetServicesErrorCode", *const NSNetServicesErrorDomain = @"NSNetServicesErrorDomain";
static NSDictionary *failed(void) { return @{NSNetServicesErrorCode : @(NSNetServicesUnknownError), NSNetServicesErrorDomain : @(kCFStreamErrorDomainNetServices)}; }

@implementation NSNetService {
  NSData *_record;
  __weak id<NSNetServiceDelegate> _delegate;
}
- (instancetype)initWithDomain:(NSString *)domain type:(NSString *)type name:(NSString *)name port:(int)port {
  if ((self = [super init])) _domain = [domain copy], _type = [type copy], _name = [name copy], _port = port;
  return self;
}
- (instancetype)initWithDomain:(NSString *)domain type:(NSString *)type name:(NSString *)name { return [self initWithDomain:domain type:type name:name port:-1]; }
- (id<NSNetServiceDelegate>)delegate { return _delegate; }
- (void)setDelegate:(id<NSNetServiceDelegate>)d { _delegate = d; }
- (NSString *)description { return [NSString stringWithFormat:@"<NSNetService %p> %@ %@ %@ %ld", self, _domain, _type, _name, (long)_port]; }
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {}
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {}
- (void)publish { [self publishWithOptions:0]; }
- (void)publishWithOptions:(NSNetServiceOptions)options {
  APXGap(self, _cmd, "Bonjour");
  [NSRunLoop.currentRunLoop performBlock:^{
    id<NSNetServiceDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(netService:didNotPublish:)]) [d netService:self didNotPublish:failed()];
  }];
}
- (void)resolveWithTimeout:(NSTimeInterval)timeout {
  APXGap(self, _cmd, "Bonjour");
  [NSRunLoop.currentRunLoop performBlock:^{
    id<NSNetServiceDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(netService:didNotResolve:)]) [d netService:self didNotResolve:failed()];
  }];
}
- (void)stop {}
- (void)startMonitoring { APXGap(self, _cmd, "Bonjour"); }
- (void)stopMonitoring {}
- (BOOL)getInputStream:(NSInputStream *__strong *)in outputStream:(NSOutputStream *__strong *)out { return NO; }  // it has no address
- (BOOL)setTXTRecordData:(NSData *)data {
  _record = [data copy];
  return YES;
}
- (NSData *)TXTRecordData { return _record; }
+ (NSData *)dataFromTXTRecordDictionary:(NSDictionary *)pairs {
  NSData *data = CFBridgingRelease(CFNetServiceCreateTXTDataWithDictionary(NULL, (__bridge CFDictionaryRef)pairs));
  if (!data) [NSException raise:NSInternalInconsistencyException format:@"an entry of a TXT record is longer than 255 bytes"];
  return data;
}
+ (NSDictionary *)dictionaryFromTXTRecordData:(NSData *)data {
  NSMutableDictionary *out = [NSMutableDictionary dictionary];
  const uint8_t *p = data.bytes, *end = p + data.length;
  for (; p < end && p + 1 + *p <= end; p += 1 + *p) {
    const uint8_t *from = p + 1, *to = from + *p, *is = memchr(from, '=', *p) ?: to;
    NSString *name = [[NSString alloc] initWithBytes:from length:(NSUInteger)(is - from) encoding:NSUTF8StringEncoding];
    if (name.length && !out[name]) out[name] = is < to ? [NSData dataWithBytes:is + 1 length:(NSUInteger)(to - is - 1)] : [NSData data];
  }
  return out;
}
@end
@implementation NSNetServiceBrowser {
  __weak id<NSNetServiceBrowserDelegate> _delegate;
}
- (id<NSNetServiceBrowserDelegate>)delegate { return _delegate; }
- (void)setDelegate:(id<NSNetServiceBrowserDelegate>)d { _delegate = d; }
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {}
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {}
- (void)_apxSearch {
  APXGap(self, _cmd, "Bonjour");
  [NSRunLoop.currentRunLoop performBlock:^{
    id<NSNetServiceBrowserDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(netServiceBrowser:didNotSearch:)]) [d netServiceBrowser:self didNotSearch:failed()];
  }];
}
- (void)searchForBrowsableDomains { [self _apxSearch]; }
- (void)searchForRegistrationDomains { [self _apxSearch]; }
- (void)searchForServicesOfType:(NSString *)type inDomain:(NSString *)domain { [self _apxSearch]; }
- (void)stop {}
@end
