// Whether there is a network: yes, by Wi-Fi, unless --no-network or `network offline` says otherwise.
// SystemConfiguration's SCNetworkReachability and Network's path monitor.
#import <Network/Network.h>
#import <SystemConfiguration/SystemConfiguration.h>
#import <SystemConfiguration/CaptiveNetwork.h>
#import <netinet/in.h>
#import "ApxSystem_Private.h"

static BOOL online(void) {
  const char *v = apx_param("noNetwork");
  return !v || *v != '1';
}

// ---- SCNetworkReachability ----
@interface __APXReachability : NSObject {
 @public
  NSString *_name;                 // or
  struct sockaddr_storage _address;
  SCNetworkReachabilityCallBack _callback;
  SCNetworkReachabilityContext _context;
  NSMutableArray *_loops;          // pairs of a CFRunLoop and a mode
  dispatch_queue_t _queue;
  SCNetworkReachabilityFlags _told;
}
@end
#define TARGET(ref) ((__bridge __APXReachability *)(ref))
static _Thread_local int gError;
static NSHashTable<__APXReachability *> *gScheduled;

static BOOL isLocal(__APXReachability *t) {
  if (t->_name) return [t->_name caseInsensitiveCompare:@"localhost"] == NSOrderedSame || [t->_name hasPrefix:@"127."];
  if (t->_address.ss_family == AF_INET)
    return ntohl(((struct sockaddr_in *)&t->_address)->sin_addr.s_addr) >> 24 == 127;
  static const uint8_t loop[16] = {[15] = 1};
  return t->_address.ss_family == AF_INET6 && !memcmp(&((struct sockaddr_in6 *)&t->_address)->sin6_addr, loop, 16);
}
static SCNetworkReachabilityFlags flagsOf(__APXReachability *t) {
  if (isLocal(t)) return kSCNetworkReachabilityFlagsReachable | kSCNetworkReachabilityFlagsIsLocalAddress;
  return online() ? kSCNetworkReachabilityFlagsReachable : 0;
}
@implementation __APXReachability
- (CFTypeID)_cfTypeID { return SCNetworkReachabilityGetTypeID(); }
- (void)dealloc { [self forget]; }
- (void)forget {
  if (_context.info && _context.release) _context.release(_context.info);
  _callback = NULL;
  _context = (SCNetworkReachabilityContext){0};
}
- (void)call {
  SCNetworkReachabilityFlags flags = flagsOf(self);
  _told = flags;
  void (^block)(void) = ^{
    if (self->_callback) self->_callback((__bridge SCNetworkReachabilityRef)self, flags, self->_context.info);
  };
  if (_queue) dispatch_async(_queue, block);
  for (NSArray *pair in _loops) {
    CFRunLoopRef loop = (__bridge CFRunLoopRef)pair[0];
    CFRunLoopPerformBlock(loop, (__bridge CFTypeRef)pair[1], block);
    CFRunLoopWakeUp(loop);
  }
}
- (void)scheduled {
  @synchronized([__APXReachability class]) {
    if (!gScheduled) {
      gScheduled = [NSHashTable weakObjectsHashTable];
      ApxParameterObserve(@"noNetwork", ^{
        NSArray *all;
        @synchronized([__APXReachability class]) { all = gScheduled.allObjects; }
        for (__APXReachability *t in all) if (flagsOf(t) != t->_told) [t call];
      });
    }
    if (_queue || _loops.count) [gScheduled addObject:self];
    else [gScheduled removeObject:self];
  }
  if (!_queue && !_loops.count) return;
  _told = flagsOf(self);
  if (_name) [self call];  // the first report of a name comes when it has been looked up
}
@end
CFTypeID SCNetworkReachabilityGetTypeID(void) { return (CFTypeID)(__bridge void *)[__APXReachability class]; }
static SCNetworkReachabilityRef invalid(void) {
  gError = kSCStatusInvalidArgument;
  return NULL;
}
SCNetworkReachabilityRef SCNetworkReachabilityCreateWithName(CFAllocatorRef allocator, const char *name) {
  if (!name || !*name) return invalid();
  __APXReachability *t = [__APXReachability new];
  t->_name = @(name);
  return (SCNetworkReachabilityRef)CFBridgingRetain(t);
}
SCNetworkReachabilityRef SCNetworkReachabilityCreateWithAddress(CFAllocatorRef allocator,
                                                                const struct sockaddr *address) {
  if (!address || address->sa_len < sizeof *address || address->sa_len > sizeof(struct sockaddr_storage))
    return invalid();
  __APXReachability *t = [__APXReachability new];
  memcpy(&t->_address, address, address->sa_len);
  return (SCNetworkReachabilityRef)CFBridgingRetain(t);
}
SCNetworkReachabilityRef SCNetworkReachabilityCreateWithAddressPair(CFAllocatorRef allocator,
                                                                    const struct sockaddr *local,
                                                                    const struct sockaddr *remote) {
  return SCNetworkReachabilityCreateWithAddress(allocator, remote ?: local);
}
Boolean SCNetworkReachabilityGetFlags(SCNetworkReachabilityRef target, SCNetworkReachabilityFlags *flags) {
  if (!target || !flags) return invalid() != NULL;
  *flags = flagsOf(TARGET(target));
  return true;
}
Boolean SCNetworkReachabilitySetCallback(SCNetworkReachabilityRef target, SCNetworkReachabilityCallBack callback,
                                         SCNetworkReachabilityContext *context) {
  if (!target) return invalid() != NULL;
  __APXReachability *t = TARGET(target);
  SCNetworkReachabilityContext new = context ? *context : (SCNetworkReachabilityContext){0};
  if (callback && new.info && new.retain) new.info = (void *)new.retain(new.info);
  [t forget];
  if (!callback) return true;
  t->_callback = callback;
  t->_context = new;
  return true;
}
Boolean SCNetworkReachabilityScheduleWithRunLoop(SCNetworkReachabilityRef target, CFRunLoopRef loop, CFStringRef mode) {
  if (!target || !loop || !mode) return invalid() != NULL;
  __APXReachability *t = TARGET(target);
  if (t->_queue) return invalid() != NULL;
  if (!t->_loops) t->_loops = [NSMutableArray array];
  [t->_loops addObject:@[ (__bridge id)loop, (__bridge NSString *)mode ]];
  [t scheduled];
  return true;
}
Boolean SCNetworkReachabilityUnscheduleFromRunLoop(SCNetworkReachabilityRef target, CFRunLoopRef loop,
                                                   CFStringRef mode) {
  if (!target || !loop || !mode) return invalid() != NULL;
  __APXReachability *t = TARGET(target);
  NSUInteger i = [t->_loops indexOfObject:@[ (__bridge id)loop, (__bridge NSString *)mode ]];
  if (!t->_loops || i == NSNotFound) return invalid() != NULL;
  [t->_loops removeObjectAtIndex:i];
  if (!t->_loops.count) [t scheduled];
  return true;
}
Boolean SCNetworkReachabilitySetDispatchQueue(SCNetworkReachabilityRef target, dispatch_queue_t queue) {
  if (!target) return invalid() != NULL;
  __APXReachability *t = TARGET(target);
  if (queue && (t->_queue || t->_loops.count)) return invalid() != NULL;
  t->_queue = queue;
  [t scheduled];
  return true;
}
int SCError(void) { return gError; }
const char *SCErrorString(int status) {
  switch (status) {
    case kSCStatusOK: return "Success!";
    case kSCStatusFailed: return "Failed!";
    case kSCStatusInvalidArgument: return "Invalid argument";
    case kSCStatusReachabilityUnknown: return "Network reachability cannot be determined";
    default: return "Unknown error";
  }
}
// The name of the Wi-Fi network needs an entitlement and a permission: without them there is none.
const CFStringRef kCNNetworkInfoKeySSIDData = CFSTR("SSIDDATA"), kCNNetworkInfoKeySSID = CFSTR("SSID"),
                  kCNNetworkInfoKeyBSSID = CFSTR("BSSID");
CFArrayRef CNCopySupportedInterfaces(void) { return (CFArrayRef)CFBridgingRetain(@[ @"en0" ]); }
CFDictionaryRef CNCopyCurrentNetworkInfo(CFStringRef interfaceName) { return NULL; }

// ---- nw_path_monitor ----
@interface __APXInterface : NSObject <OS_nw_interface>
@end
@implementation __APXInterface
@end
@interface __APXPath : NSObject <OS_nw_path> {
 @public
  BOOL _satisfied;
}
@end
@implementation __APXPath
@end
@interface __APXPathMonitor : NSObject <OS_nw_path_monitor> {
 @public
  nw_interface_type_t _type;  // what it asks for
  BOOL _typed, _started, _cancelled;
  unsigned _prohibited;       // a bit for each type
  dispatch_queue_t _queue;
  nw_path_monitor_update_handler_t _update;
  nw_path_monitor_cancel_handler_t _cancel;
  __APXPath *_last;
}
@end
static NSMutableSet<__APXPathMonitor *> *gMonitors;  // those that run; a cancelled one goes
@implementation __APXPathMonitor
- (void)look {
  BOOL wifi = (!_typed || _type == nw_interface_type_wifi) && !(_prohibited & 1u << nw_interface_type_wifi);
  dispatch_async(_queue ?: dispatch_get_main_queue(), ^{
    BOOL satisfied = wifi && online();
    if (self->_cancelled || (self->_last && self->_last->_satisfied == satisfied)) return;
    __APXPath *path = [__APXPath new];
    path->_satisfied = satisfied;
    self->_last = path;
    if (self->_update) self->_update(path);
  });
}
@end
#define MONITOR(m) ((__APXPathMonitor *)(m))
nw_path_monitor_t nw_path_monitor_create(void) { return [__APXPathMonitor new]; }
nw_path_monitor_t nw_path_monitor_create_with_type(nw_interface_type_t type) {
  __APXPathMonitor *m = [__APXPathMonitor new];
  m->_typed = YES;
  m->_type = type;
  return m;
}
void nw_path_monitor_prohibit_interface_type(nw_path_monitor_t m, nw_interface_type_t type) {
  MONITOR(m)->_prohibited |= 1u << type;
}
void nw_path_monitor_set_queue(nw_path_monitor_t m, dispatch_queue_t queue) { MONITOR(m)->_queue = queue; }
void nw_path_monitor_set_update_handler(nw_path_monitor_t m, nw_path_monitor_update_handler_t handler) {
  MONITOR(m)->_update = [handler copy];
}
void nw_path_monitor_set_cancel_handler(nw_path_monitor_t m, nw_path_monitor_cancel_handler_t handler) {
  MONITOR(m)->_cancel = [handler copy];
}
void nw_path_monitor_start(nw_path_monitor_t m) {
  if (!m || MONITOR(m)->_started || MONITOR(m)->_cancelled) return;
  MONITOR(m)->_started = YES;
  @synchronized([__APXPathMonitor class]) {
    if (!gMonitors) {
      gMonitors = [NSMutableSet set];
      ApxParameterObserve(@"noNetwork", ^{
        NSArray *all;
        @synchronized([__APXPathMonitor class]) { all = gMonitors.allObjects; }
        for (__APXPathMonitor *one in all) [one look];
      });
    }
    [gMonitors addObject:MONITOR(m)];
  }
  [MONITOR(m) look];
}
void nw_path_monitor_cancel(nw_path_monitor_t monitor) {
  __APXPathMonitor *m = MONITOR(monitor);
  if (!m || m->_cancelled) return;
  m->_cancelled = YES;
  @synchronized([__APXPathMonitor class]) { [gMonitors removeObject:m]; }
  dispatch_async(m->_queue ?: dispatch_get_main_queue(), ^{
    if (m->_cancel) m->_cancel();
    m->_cancel = nil;
    m->_update = nil;
  });
}
#define HAS(path) ((path) && ((__APXPath *)(path))->_satisfied)
nw_path_status_t nw_path_get_status(nw_path_t path) {
  return !path ? nw_path_status_invalid : HAS(path) ? nw_path_status_satisfied : nw_path_status_unsatisfied;
}
nw_path_unsatisfied_reason_t nw_path_get_unsatisfied_reason(nw_path_t path) {
  return nw_path_unsatisfied_reason_not_available;
}
void nw_path_enumerate_interfaces(nw_path_t path, nw_path_enumerate_interfaces_block_t block) {
  if (HAS(path)) block([__APXInterface new]);
}
bool nw_path_is_equal(nw_path_t a, nw_path_t b) { return a == b || (a && b && HAS(a) == HAS(b)); }
bool nw_path_is_expensive(nw_path_t path) { return false; }
bool nw_path_is_constrained(nw_path_t path) { return false; }
bool nw_path_has_ipv4(nw_path_t path) { return HAS(path); }
bool nw_path_has_ipv6(nw_path_t path) { return false; }
bool nw_path_has_dns(nw_path_t path) { return HAS(path); }
bool nw_path_uses_interface_type(nw_path_t path, nw_interface_type_t type) {
  return HAS(path) && type == nw_interface_type_wifi;
}
nw_interface_type_t nw_interface_get_type(nw_interface_t interface) { return nw_interface_type_wifi; }
const char *nw_interface_get_name(nw_interface_t interface) { return "en0"; }
uint32_t nw_interface_get_index(nw_interface_t interface) { return 2; }
void *nw_retain(void *object) { return object ? (void *)CFRetain(object) : NULL; }
void nw_release(void *object) { if (object) CFRelease(object); }
