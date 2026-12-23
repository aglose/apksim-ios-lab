// Streams over a TCP connection, plain or with TLS. A thread moves the bytes between the socket and the two streams' queues.
#import "Stream_Private.h"
#import "URLLoading_Private.h"
#include <CFNetwork/CFNetwork.h>
#include <Security/SecureTransport.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <stdatomic.h>
#include <sys/socket.h>
#include <unistd.h>

#define NAME(name) const CFStringRef name = CFSTR(#name)
NAME(kCFStreamPropertySocketNativeHandle);
NAME(kCFStreamPropertySSLContext);
NAME(kCFStreamPropertySSLPeerTrust);
NAME(kCFStreamPropertySSLPeerCertificates);
NAME(kCFStreamPropertySSLSettings);
NAME(kCFStreamSSLLevel);
NAME(kCFStreamSSLCertificates);
NAME(kCFStreamSSLIsServer);
NAME(kCFStreamSSLPeerName);
NAME(kCFStreamSSLValidatesCertificateChain);
NAME(kCFStreamSSLAllowsAnyRoot);
NAME(kCFStreamSSLAllowsExpiredCertificates);
NAME(kCFStreamSSLAllowsExpiredRoots);
NAME(kCFStreamPropertySocketSecurityLevel);
NAME(kCFStreamSocketSecurityLevelNone);
NAME(kCFStreamSocketSecurityLevelTLSv1);
NAME(kCFStreamSocketSecurityLevelNegotiatedSSL);
NAME(kCFStreamPropertyShouldCloseNativeSocket);
NAME(kCFStreamPropertySocketRemoteHost);
NAME(kCFStreamNetworkServiceType);
NAME(kCFStreamNetworkServiceTypeVoIP);
NAME(kCFStreamNetworkServiceTypeVideo);
NAME(kCFStreamNetworkServiceTypeBackground);
NAME(kCFStreamNetworkServiceTypeVoice);
const int kCFStreamErrorDomainSSL = 3, kCFStreamErrorDomainSOCKS = 5;
const SInt32 kCFStreamErrorDomainHTTP = 4, kCFStreamErrorDomainNetServices = 10, kCFStreamErrorDomainNetDB = 12, kCFStreamErrorDomainSystemConfiguration = 13;
NSStreamSocketSecurityLevel const NSStreamSocketSecurityLevelNone = @"kCFStreamSocketSecurityLevelNone", NSStreamSocketSecurityLevelSSLv2 = @"kCFStreamSocketSecurityLevelSSLv2",
                                  NSStreamSocketSecurityLevelSSLv3 = @"kCFStreamSocketSecurityLevelSSLv3", NSStreamSocketSecurityLevelTLSv1 = @"kCFStreamSocketSecurityLevelTLSv1",
                                  NSStreamSocketSecurityLevelNegotiatedSSL = @"kCFStreamSocketSecurityLevelNegotiatedSSL";
NSStreamPropertyKey const NSStreamSOCKSProxyConfigurationKey = @"kCFStreamPropertySOCKSProxy";
NSStreamSOCKSProxyConfiguration const NSStreamSOCKSProxyHostKey = @"SOCKSProxy", NSStreamSOCKSProxyPortKey = @"SOCKSPort", NSStreamSOCKSProxyVersionKey = @"kCFStreamPropertySOCKSVersion",
                                      NSStreamSOCKSProxyUserKey = @"kCFStreamPropertySOCKSUser", NSStreamSOCKSProxyPasswordKey = @"kCFStreamPropertySOCKSPassword";
NSStreamSOCKSProxyVersion const NSStreamSOCKSProxyVersion4 = @"kCFStreamSocketSOCKSVersion4", NSStreamSOCKSProxyVersion5 = @"kCFStreamSocketSOCKSVersion5";
NSStreamNetworkServiceTypeValue const NSStreamNetworkServiceTypeVoIP = @"kCFStreamNetworkServiceTypeVoIP", NSStreamNetworkServiceTypeVideo = @"kCFStreamNetworkServiceTypeVideo",
                                      NSStreamNetworkServiceTypeBackground = @"kCFStreamNetworkServiceTypeBackground", NSStreamNetworkServiceTypeVoice = @"kCFStreamNetworkServiceTypeVoice",
                                      NSStreamNetworkServiceTypeCallSignaling = @"kCFStreamNetworkServiceTypeCallSignaling";
NSErrorDomain const NSStreamSocketSSLErrorDomain = @"NSStreamSocketSSLErrorDomain", NSStreamSOCKSErrorDomain = @"NSStreamSOCKSErrorDomain";

enum { ROOM = 65536, CONNECT_MS = 75000 };  // the system's own limit for a TCP connection
#define KEY(name) ((__bridge NSString *)(name))

@implementation __APXSocketStreams {
 @public
  NSString *_host;
  NSInteger _port;
  int _given;       // the descriptor that the app knows, which may be its own to use and to close
  int _fd;          // another one of the same socket, for these streams, from when they are opened until the thread ends
  BOOL _closes;     // _given goes with the streams
  BOOL _secure;     // TLS is wanted or in force
  int _wake[2];
  atomic_bool _started, _told;
  __weak __APXStreamPipe *_in;
  __weak __APXStreamPipe *_out;
  NSMutableDictionary *_properties;  // @synchronized(self), and what follows
  NSDictionary *_wanted;             // TLS settings that are not in force yet
  __APXStreamPipe *_rest;            // _out once the app closed it, until the thread has ended
  BOOL _over;                        // it has
  atomic_bool _lost;                 // a direct write took the socket's error, and what comes now seems to end well
  id _trust;
  ApxTls *_tls;  // the thread's
}
- (instancetype)initWithHost:(NSString *)host port:(NSInteger)port fd:(int)fd {
  if (!(self = [super init])) return nil;
  _host = [host copy], _port = port, _given = fd, _fd = -1, _closes = host != nil;
  _properties = [NSMutableDictionary dictionary];
  if (host) _properties[KEY(kCFStreamPropertySocketRemoteHostName)] = _host, _properties[KEY(kCFStreamPropertySocketRemotePortNumber)] = @(port);
  apx_pipe(_wake);
  return self;
}
- (void)dealloc {
  apx_tls_close(_tls);
  if (_given >= 0 && _closes) close(_given);
  close(_wake[0]);
  close(_wake[1]);
}
- (id)propertyForKey:(NSString *)key {
  @synchronized(self) {
    if ([key isEqualToString:KEY(kCFStreamPropertySocketNativeHandle)]) return _given >= 0 ? [NSData dataWithBytes:&_given length:sizeof _given] : nil;
    if ([key isEqualToString:KEY(kCFStreamPropertySSLPeerTrust)]) return _trust;
    return _properties[key];
  }
}
// What the app writes from now on goes out after the handshake, and only what is there already goes out as it is.
- (void)want:(NSDictionary *)settings {
  __APXStreamPipe *out = _out;
  if (settings || _wanted) _secure = settings != nil;
  if (out && !_wanted != !settings) {
    [out->_lock lock];
    out->_plain = settings ? out->_bytes.length : NSNotFound;
    [out->_lock unlock];
  }
  _wanted = settings;
}
- (BOOL)setProperty:(id)value forKey:(NSString *)key {
  @synchronized(self) {
    _properties[key] = value;
    if ([key isEqualToString:KEY(kCFStreamPropertyShouldCloseNativeSocket)]) _closes = [value boolValue];
    else if ([key isEqualToString:KEY(kCFStreamPropertySSLSettings)]) [self want:value];
    else if ([key isEqualToString:NSStreamSocketSecurityLevelKey]) {
      if ([value isEqual:NSStreamSocketSecurityLevelNone]) [self want:nil];
      else if (!_wanted) [self want:@{}];
    } else if ([key isEqualToString:NSStreamSOCKSProxyConfigurationKey]) apx_gap("a stream over a SOCKS proxy");
  }
  [self moved];
  return YES;
}
- (void)moved {
  if (atomic_load(&_started) && !atomic_exchange(&_told, true)) write(_wake[1], "", 1);
}
- (void)keep:(__APXStreamPipe *)p {
  @synchronized(self) {
    if (atomic_load(&_started) && !_over) _rest = p;
  }
}
static void run(void *ctx) {
  @autoreleasepool { [(__bridge_transfer __APXSocketStreams *)ctx run]; }
}
static int another(int fd) { return fcntl(fd, F_DUPFD_CLOEXEC, 0); }
- (void)open {
  if (atomic_exchange(&_started, true)) return;
  if (_given >= 0) _fd = another(_given);
  apx_worker(run, (void *)CFBridgingRetain(self));
}
- (void)takeWake {
  char c[8];
  struct pollfd p = {_wake[0], POLLIN, 0};
  if (poll(&p, 1, 0) > 0) read(_wake[0], c, sizeof c);
  atomic_store(&_told, false);  // cleared last: were it set with the byte taken, nobody would be heard any more
}

static NSError *posix(int code) { return [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:nil]; }
static BOOL left(__APXStreamPipe *in, __APXStreamPipe *out) { return (!in || in->_readerClosed) && (!out || out->_writerClosed); }

- (NSError *)connect {
  const char *offline = apx_param("noNetwork");
  if (offline && *offline == '1' && ![_host isEqualToString:@"localhost"] && ![_host hasPrefix:@"127."]) return posix(ENETDOWN);
  struct addrinfo hints = {.ai_socktype = SOCK_STREAM, .ai_family = AF_UNSPEC}, *found = NULL;
  int failed = getaddrinfo(_host.UTF8String, [NSString stringWithFormat:@"%ld", (long)_port].UTF8String, &hints, &found);
  if (failed) return [NSError errorWithDomain:KEY(kCFErrorDomainCFNetwork) code:kCFHostErrorUnknown userInfo:@{@"kCFGetAddrInfoFailureKey" : @(failed)}];
  int error = EHOSTUNREACH;
  for (struct addrinfo *a = found; a; a = a->ai_next) {
    int fd = socket(a->ai_family, a->ai_socktype, a->ai_protocol);
    if (fd < 0) continue;
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
    error = connect(fd, a->ai_addr, a->ai_addrlen) ? errno : 0;
    double until = apx_now() + CONNECT_MS / 1000;
    while (error == EINPROGRESS) {
      struct pollfd p[2] = {{fd, POLLOUT, 0}, {_wake[0], POLLIN, 0}};
      int n = poll(p, 2, CONNECT_MS);
      if (p[1].revents) [self takeWake];
      if (left(_in, _out)) error = ECANCELED;
      else if (p[0].revents) {
        socklen_t size = sizeof error;
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size);
      } else if (n < 1 || apx_now() > until) error = ETIMEDOUT;
    }
    if (!error) {
      @synchronized(self) { _given = fd, _fd = another(fd); }
      break;
    }
    close(fd);
    if (error == ECANCELED) break;
  }
  freeaddrinfo(found);
  return error ? posix(error) : nil;
}

static void got_chain(void *ctx, const char *const *pem, int count) {
  __APXSocketStreams *me = (__bridge __APXSocketStreams *)ctx;
  NSMutableArray *all = [NSMutableArray array];
  for (int i = 0; i < count; i++) {
    NSData *der = APXDataOfPEM(pem[i]);
    if (der) [all addObject:der];
  }
  id trust = CFBridgingRelease(APXTrustCreate(all, me->_host ?: @"", NO));
  @synchronized(me) { me->_trust = trust; }
}
- (NSError *)startTLS:(NSDictionary *)settings {
  id name = settings[KEY(kCFStreamSSLPeerName)] ?: _host, checked = settings[KEY(kCFStreamSSLValidatesCertificateChain)];
  if ([settings[KEY(kCFStreamSSLIsServer)] boolValue]) {
    apx_gap("a stream that is the server's side of TLS");
    return [NSError errorWithDomain:NSOSStatusErrorDomain code:errSSLInternal userInfo:nil];
  }
  BOOL named = [name isKindOfClass:NSString.class] && [name length];
  int verify = checked && ![checked boolValue] ? 0 : named ? 2 : 1, error = 0;
  _tls = apx_tls_open(_fd, named ? [name UTF8String] : "localhost", verify, 60000, got_chain, (__bridge void *)self, &error);
  if (_tls) return nil;
  OSStatus status = error == NSURLErrorServerCertificateHasBadDate ? errSSLCertExpired : error == NSURLErrorServerCertificateNotYetValid ? errSSLCertNotYetValid
                  : error <= NSURLErrorServerCertificateUntrusted && error > NSURLErrorClientCertificateRejected ? errSSLXCertChainInvalid : errSSLClosedAbort;
  return [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
}

// Bytes, 0 at the end, -1 not now, -2 lost.
static long plain(ssize_t n) { return n >= 0 ? n : errno == EAGAIN || errno == EINTR ? -1 : -2; }
- (long)receive:(uint8_t *)to length:(size_t)n { return _tls ? apx_tls_recv(_tls, to, n) : plain(recv(_fd, to, n, 0)); }
- (long)send:(const uint8_t *)from length:(size_t)n { return _tls ? apx_tls_send(_tls, from, n) : plain(send(_fd, from, n, 0)); }
// On iOS the bytes that a write took are in the socket when it returns. An app that keeps the descriptor sees the difference:
// it writes to it as well, shuts it down or closes it.
- (BOOL)direct { return !_closes && !_secure; }
- (NSInteger)write:(const uint8_t *)bytes length:(NSUInteger)n to:(__APXStreamPipe *)out {
  long sent = plain(send(_fd, bytes, n, 0));
  if (sent == -2) {
    if (errno != EPIPE) atomic_store(&_lost, true);  // EPIPE: only this direction is over, or the peer had ended its own before
    out->_failure = posix(EPIPE);
  } else if (![self writable]) {
    out->_full = YES;
    [self moved];  // the thread waits for space
  }
  return sent;
}
// Whether what comes ended with the connection. A write that is about to say so has its pipe's lock.
- (BOOL)lost {
  __APXStreamPipe *out = _out;
  NSCondition *lock = out ? out->_lock : nil;
  [lock lock];
  [lock unlock];
  return atomic_load(&_lost);
}
- (BOOL)writable {
  struct pollfd p = {_fd, POLLOUT, 0};
  return poll(&p, 1, 0) > 0;
}

- (void)tell:(NSError *)failure {  // the socket is open, or lost
  for (__APXStreamPipe *p in @[ _in ?: (id)NSNull.null, _out ?: (id)NSNull.null ]) {
    if ((id)p == NSNull.null) continue;
    [p->_lock lock];
    p->_connecting = NO;
    p->_failure = failure;
    [p->_lock broadcast];
    [p->_lock unlock];
    [p->_input _apxWake];
    [p->_output _apxWake];
  }
}
- (void)run {
  NSError *failure = _host ? [self connect] : nil;
  if (!failure) {
    int on = 1;
    setsockopt(_fd, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
    setsockopt(_fd, IPPROTO_TCP, TCP_NODELAY, &on, sizeof on);
    fcntl(_fd, F_SETFL, fcntl(_fd, F_GETFL) | O_NONBLOCK);
  }
  BOOL open = NO, ended = NO;
  uint8_t *room = malloc(ROOM);
  double leftAt = 0;
  while (!failure) {
    @autoreleasepool {
      [self takeWake];
      __APXStreamPipe *in = _in, *out = _out;
      BOOL moved = NO, gone = left(in, out);  // asked before the bytes are looked at: more cannot come after it
      if (out) {
        [out->_lock lock];
        size_t n = MIN(MIN(out->_bytes.length, out->_plain), ROOM);
        memcpy(room, out->_bytes.bytes, n);
        [out->_lock unlock];
        long sent = n && open ? [self send:room length:n] : -1;
        if (sent == -2) failure = posix(EPIPE);
        if (sent > 0) {
          moved = YES;
          [out->_lock lock];
          [out->_bytes replaceBytesInRange:NSMakeRange(0, (NSUInteger)sent) withBytes:NULL length:0];
          if (out->_plain != NSNotFound) out->_plain -= (NSUInteger)sent;
          [out->_lock broadcast];
          [out->_lock unlock];
          [out->_output _apxWake];
        }
      }
      if (out && out->_full && [self writable]) {
        moved = YES;
        [out->_lock lock];
        out->_full = NO;
        [out->_lock broadcast];
        [out->_lock unlock];
        [out->_output _apxWake];
      }
      BOOL pending = out && out->_bytes.length, full = out && out->_full;
      NSDictionary *settings = nil;
      @synchronized(self) {
        if (_wanted && !(out && out->_plain)) {
          settings = _wanted, _wanted = nil;
          if (out) out->_plain = NSNotFound;
        }
      }
      if (settings && !_tls && !failure) {
        failure = [self startTLS:settings];
        if (in) in->_there = NO;
        moved = YES;
      }
      if (!open && !failure) {
        open = moved = YES;
        [self tell:nil];
      }
      if (gone) {  // but what they wrote is not
        if (!leftAt) leftAt = apx_now();
        if (!pending || apx_now() - leftAt > 5) break;
      }
      size_t space = !in || in->_readerClosed || ended || failure ? 0 : in->_capacity - MIN(in->_bytes.length, in->_capacity);
      // A socket that the app gave may be read by the app as well (GCDAsyncSocket only wants to hear of its end): what
      // nobody has asked these streams for stays in it.
      BOOL watch = NO;
      if (space && !_host && !_tls) {
        [in->_lock lock];
        space = MIN(space, in->_asked);
        watch = !space && !in->_there;
        [in->_lock unlock];
      }
      if (watch) {
        char c;
        long n = plain(recv(_fd, &c, 1, MSG_PEEK));
        if (!n && [self lost]) n = -2;
        if (n == -2) failure = posix(ECONNRESET);
        if (n >= 0) {
          moved = YES;
          [in->_lock lock];
          if (n) in->_there = YES;
          else in->_writerClosed = ended = YES;
          [in->_lock broadcast];
          [in->_lock unlock];
          [in->_input _apxWake];
        }
      }
      if (space) {
        long got = [self receive:room length:MIN(space, ROOM)];
        if (!got && [self lost]) got = -2;
        if (got == -2) failure = posix(ECONNRESET);
        if (got >= 0) {
          moved = YES;
          [in->_lock lock];
          if (got) [in->_bytes appendBytes:room length:(NSUInteger)got];
          else in->_writerClosed = ended = YES;
          in->_asked = 0;
          [in->_lock broadcast];
          [in->_lock unlock];
          [in->_input _apxWake];
        }
      }
      if (moved || failure) continue;
      in = out = nil;
      struct pollfd p[2] = {{_wake[0], POLLIN, 0}, {_fd, (short)((space || watch ? POLLIN : 0) | (pending || full ? POLLOUT : 0)), 0}};
      poll(p, space || watch || pending || full ? 2 : 1, leftAt ? 100 : -1);
    }
  }
  free(room);
  if (failure) [self tell:failure];
  @synchronized(self) {
    apx_tls_close(_tls);
    _tls = NULL;
    if (_fd >= 0) close(_fd);
    if (_given >= 0 && _closes) close(_given), _given = -1;
    _fd = -1;
    _over = YES;
    _rest = nil;
  }
}
@end

void APXSocketStreams(NSString *host, NSInteger port, int fd, NSInputStream **in, NSOutputStream **out) {
  __APXSocketStreams *s = [[__APXSocketStreams alloc] initWithHost:host port:port fd:fd];
  __APXStreamPipe *from = [[__APXStreamPipe alloc] initWithCapacity:ROOM], *to = [[__APXStreamPipe alloc] initWithCapacity:ROOM];
  from->_socket = to->_socket = s;
  from->_connecting = to->_connecting = YES;
  NSInputStream *i = [[NSInputStream alloc] _initApxWithPipe:from];
  NSOutputStream *o = [[NSOutputStream alloc] _initApxWithPipe:to];
  from->_input = i, to->_output = o, s->_in = from, s->_out = to;
  // One that nobody asked for is closed: the connection does not wait for it to go.
  if (in) *in = i;
  else [i close];
  if (out) *out = o;
  else [o close];
}

@implementation NSStream (NSSocketStreamCreationExtensions)
+ (void)getStreamsToHostWithName:(NSString *)host port:(NSInteger)port inputStream:(NSInputStream **)in outputStream:(NSOutputStream **)out {
  APXSocketStreams(host, port, -1, in, out);
}
@end
