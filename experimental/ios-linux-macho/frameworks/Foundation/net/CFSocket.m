// CFSocket: a BSD socket whose events come to a run loop.
#import "Net_Private.h"
#import <CoreFoundation/CFSocket.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdatomic.h>
#include <sys/socket.h>
#include <unistd.h>

enum { READS = 3 };  // reading, accepting or data: one of them

@interface __APXSocket : NSObject {
 @package
  int _fd;
  CFOptionFlags _types, _flags, _enabled;
  CFSocketCallBack _callback;
  CFSocketContext _context;
  BOOL _valid, _connected;  // _connected: the app knows how the connection went
  dispatch_source_t _watch[2];  // to read, to write: made when first wanted, and paused from an event until the callback was called
  BOOL _paused[2];
  atomic_uint _ready;  // CFSocketCallBackType, of what has happened
  CFRunLoopSourceRef _source;
  NSHashTable *_loops;
}
- (void)look;
@end
static __APXSocket *K(CFSocketRef s) { return (__bridge __APXSocket *)s; }

@implementation __APXSocket
- (CFTypeID)_cfTypeID { return CFSocketGetTypeID(); }
- (NSString *)description { return [NSString stringWithFormat:@"<CFSocket %p>{valid = %s, socket = %d}", self, _valid ? "Yes" : "No", _fd]; }
- (void)dealloc { [self invalidate]; }
- (void)invalidate {
  if (!_valid) return;
  _valid = NO;
  for (int i = 0; i < 2; i++) {
    if (!_watch[i]) continue;
    dispatch_source_cancel(_watch[i]);
    if (_paused[i]) dispatch_resume(_watch[i]);
    _watch[i] = nil;
  }
  if (_source) {
    CFRunLoopSourceInvalidate(_source);
    CFRelease(_source);
    _source = NULL;
  }
  if (_flags & kCFSocketCloseOnInvalidate) close(_fd);
  if (_context.release && _context.info) _context.release(_context.info);
  _context.info = NULL;
}
// Waits for what the enabled callbacks need.
- (void)look {
  if (!_valid || !_source) return;
  CFOptionFlags wanted[2] = {_enabled & _types & READS, _enabled & _types & kCFSocketWriteCallBack};
  if (!_connected) wanted[1] |= _types & kCFSocketConnectCallBack;  // once: what is connected can always be written to
  for (int i = 0; i < 2; i++) {
    if (!wanted[i]) continue;
    if (!_watch[i]) {
      __weak __APXSocket *me = self;
      dispatch_source_t w = dispatch_source_create(i ? DISPATCH_SOURCE_TYPE_WRITE : DISPATCH_SOURCE_TYPE_READ, (uintptr_t)_fd, 0, dispatch_get_global_queue(0, 0));
      dispatch_source_set_event_handler(w, ^{ [me ready:i]; });
      _watch[i] = w;
      dispatch_resume(w);
    } else if (_paused[i]) {
      _paused[i] = NO;
      dispatch_resume(_watch[i]);
    }
  }
}
- (void)ready:(int)i {
  @synchronized(self) {
    if (!_valid || _paused[i]) return;
    _paused[i] = YES;
    dispatch_suspend(_watch[i]);
    atomic_fetch_or(&_ready, 1u << i);
    if (_source) CFRunLoopSourceSignal(_source);
    for (NSRunLoop *loop in _loops) CFRunLoopWakeUp(loop.getCFRunLoop);
  }
}
- (void)call:(CFSocketCallBackType)type address:(NSData *)address data:(const void *)data {
  if (_callback) _callback((__bridge CFSocketRef)self, type, (__bridge CFDataRef)address, data, _context.info);
}
static NSData *address_of(int (*get)(int, struct sockaddr *, socklen_t *), int fd) {
  struct sockaddr_storage a;
  socklen_t n = sizeof a;
  return get(fd, (struct sockaddr *)&a, &n) ? nil : [NSData dataWithBytes:&a length:n];
}
static int type_of(int fd) {
  int type = 0;
  socklen_t n = sizeof type;
  getsockopt(fd, SOL_SOCKET, SO_TYPE, &type, &n);
  return type;
}
- (void)perform {
  __APXSocket *keep = self;  // a callback may let go of it
  unsigned ready = atomic_exchange(&_ready, 0);
  if (!_valid) return;
  // First how a connection went: a read would take the error from the socket.
  unsigned tells = (_types & READS) == kCFSocketAcceptCallBack ? 2 : 3;
  if (ready & tells && !_connected && (_types & kCFSocketConnectCallBack)) {
    SInt32 error = 0;
    socklen_t n = sizeof error;
    getsockopt(_fd, SOL_SOCKET, SO_ERROR, &error, &n);
    _connected = YES;
    ready &= ~2u;
    [self call:kCFSocketConnectCallBack address:nil data:error ? &error : NULL];
  }
  if (ready & 1 && _valid && (_enabled & _types & READS)) {
    CFSocketCallBackType type = _types & READS;
    if (!(_flags & type)) _enabled &= ~type;  // not enabled again by itself
    if (type == kCFSocketReadCallBack) [self call:type address:nil data:NULL];
    else if (type == kCFSocketAcceptCallBack) {
      struct sockaddr_storage a;
      socklen_t n = sizeof a;
      CFSocketNativeHandle fd = accept(_fd, (struct sockaddr *)&a, &n);
      if (fd >= 0) [self call:type address:[NSData dataWithBytes:&a length:n] data:&fd];
    } else {
      uint8_t bytes[65536];
      struct sockaddr_storage a;
      socklen_t n = sizeof a;
      ssize_t got = recvfrom(_fd, bytes, sizeof bytes, 0, (struct sockaddr *)&a, &n);
      if (!got && type_of(_fd) == SOCK_STREAM) _enabled &= ~type;  // the end is an empty piece of data, once
      if (got >= 0) [self call:type address:n ? [NSData dataWithBytes:&a length:n] : address_of(getpeername, _fd) data:(__bridge CFDataRef)[NSData dataWithBytes:bytes length:got]];
    }
  }
  if (ready & 2 && keep->_valid && (_enabled & _types & kCFSocketWriteCallBack)) {
    if (!(_flags & kCFSocketAutomaticallyReenableWriteCallBack)) _enabled &= ~kCFSocketWriteCallBack;
    [self call:kCFSocketWriteCallBack address:nil data:NULL];
  }
  @synchronized(self) { [self look]; }
}
@end

CFTypeID CFSocketGetTypeID(void) { return (CFTypeID)(__bridge void *)__APXSocket.class; }
CFSocketRef CFSocketCreateWithNative(CFAllocatorRef a, CFSocketNativeHandle fd, CFOptionFlags types, CFSocketCallBack callback, const CFSocketContext *context) {
  if (fd < 0) return NULL;
  __APXSocket *s = [__APXSocket new];
  s->_fd = fd, s->_types = s->_enabled = types, s->_callback = callback, s->_valid = YES;
  s->_flags = kCFSocketCloseOnInvalidate | READS;
  s->_loops = [NSHashTable weakObjectsHashTable];
  if (context) s->_context = *context;
  if (s->_context.retain && s->_context.info) s->_context.info = (void *)s->_context.retain(s->_context.info);
  return (CFSocketRef)CFBridgingRetain(s);
}
CFSocketRef CFSocketCreate(CFAllocatorRef a, SInt32 family, SInt32 type, SInt32 protocol, CFOptionFlags types, CFSocketCallBack callback, const CFSocketContext *context) {
  if (family <= 0) family = PF_INET;
  if (family == PF_INET || family == PF_INET6) {
    if (type <= 0) type = SOCK_STREAM;
    if (protocol <= 0) protocol = type == SOCK_STREAM ? IPPROTO_TCP : type == SOCK_DGRAM ? IPPROTO_UDP : protocol;
  }
  return CFSocketCreateWithNative(a, socket(family, type, protocol), types, callback, context);
}
CFSocketError CFSocketSetAddress(CFSocketRef ref, CFDataRef address) {
  __APXSocket *s = K(ref);
  if (!address || bind(s->_fd, (const struct sockaddr *)CFDataGetBytePtr(address), (socklen_t)CFDataGetLength(address))) return kCFSocketError;
  return type_of(s->_fd) == SOCK_STREAM && listen(s->_fd, 256) ? kCFSocketError : kCFSocketSuccess;
}
CFSocketError CFSocketConnectToAddress(CFSocketRef ref, CFDataRef address, CFTimeInterval timeout) {
  __APXSocket *s = K(ref);
  if (!address) return kCFSocketError;
  int flags = fcntl(s->_fd, F_GETFL);
  fcntl(s->_fd, F_SETFL, flags | O_NONBLOCK);
  int r = connect(s->_fd, (const struct sockaddr *)CFDataGetBytePtr(address), (socklen_t)CFDataGetLength(address)), error = r ? errno : 0;
  if (timeout < 0) {  // in the background: the connect callback says how it went, and the socket stays as it is
    fcntl(s->_fd, F_SETFL, flags);
    if (error == EINPROGRESS) @synchronized(s) {
      s->_connected = NO;  // another attempt may have failed before
      [s look];
    }
    return r && error != EINPROGRESS ? kCFSocketError : kCFSocketSuccess;
  }
  if (error == EINPROGRESS) {
    struct pollfd p = {s->_fd, POLLOUT, 0};
    if (poll(&p, 1, (int)MIN(timeout * 1000, 1e9)) <= 0) error = ETIMEDOUT;
    else {
      socklen_t n = sizeof error;
      getsockopt(s->_fd, SOL_SOCKET, SO_ERROR, &error, &n);
    }
  }
  fcntl(s->_fd, F_SETFL, flags);
  if (error != ETIMEDOUT) s->_connected = YES;  // what the caller is told here, no callback says again
  return !error ? kCFSocketSuccess : error == ETIMEDOUT ? kCFSocketTimeout : kCFSocketError;
}
void CFSocketInvalidate(CFSocketRef s) { @synchronized(K(s)) { [K(s) invalidate]; } }
Boolean CFSocketIsValid(CFSocketRef s) { return K(s)->_valid; }
CFDataRef CFSocketCopyAddress(CFSocketRef s) { return (CFDataRef)CFBridgingRetain(address_of(getsockname, K(s)->_fd)); }
CFDataRef CFSocketCopyPeerAddress(CFSocketRef s) { return (CFDataRef)CFBridgingRetain(address_of(getpeername, K(s)->_fd)); }
void CFSocketGetContext(CFSocketRef s, CFSocketContext *context) { *context = K(s)->_context; }
CFSocketNativeHandle CFSocketGetNative(CFSocketRef s) { return K(s)->_fd; }
CFOptionFlags CFSocketGetSocketFlags(CFSocketRef s) { return K(s)->_flags; }
void CFSocketSetSocketFlags(CFSocketRef s, CFOptionFlags flags) { K(s)->_flags = flags; }
void CFSocketDisableCallBacks(CFSocketRef s, CFOptionFlags types) { K(s)->_enabled &= ~types; }
void CFSocketEnableCallBacks(CFSocketRef s, CFOptionFlags types) {
  @synchronized(K(s)) {
    K(s)->_enabled |= types & K(s)->_types;
    [K(s) look];
  }
}
CFSocketError CFSocketSendData(CFSocketRef s, CFDataRef address, CFDataRef data, CFTimeInterval timeout) {
  struct pollfd p = {K(s)->_fd, POLLOUT, 0};
  if (timeout > 0 && poll(&p, 1, (int)MIN(timeout * 1000, 1e9)) <= 0) return kCFSocketTimeout;
  const struct sockaddr *to = address ? (const struct sockaddr *)CFDataGetBytePtr(address) : NULL;
  ssize_t n = sendto(K(s)->_fd, CFDataGetBytePtr(data), (size_t)CFDataGetLength(data), 0, to, address ? (socklen_t)CFDataGetLength(address) : 0);
  return n < 0 ? kCFSocketError : kCFSocketSuccess;
}

static const void *keep(const void *info) { return CFRetain(info); }
static void drop(const void *info) { CFRelease(info); }
static void scheduled(void *info, CFRunLoopRef loop, CFRunLoopMode mode) {
  __APXSocket *s = K(info);
  @synchronized(s) {
    [s->_loops addObject:(__bridge NSRunLoop *)loop];
    [s look];
  }
}
static void perform(void *info) { [K(info) perform]; }
CFRunLoopSourceRef CFSocketCreateRunLoopSource(CFAllocatorRef a, CFSocketRef ref, CFIndex order) {
  __APXSocket *s = K(ref);
  if (!s->_valid) return NULL;
  if (!s->_source) {
    CFRunLoopSourceContext context = {.info = (void *)ref, .retain = keep, .release = drop, .schedule = scheduled, .perform = perform};
    s->_source = CFRunLoopSourceCreate(a, order, &context);
  }
  return (CFRunLoopSourceRef)CFRetain(s->_source);
}
