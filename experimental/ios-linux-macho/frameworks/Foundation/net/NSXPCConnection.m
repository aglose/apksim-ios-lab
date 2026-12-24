// There is no other process to connect to: a connection is one whose service does not exist. Calls go to the error handler of
// the proxy they are made on, and the connection says that it is invalid.
#import "Foundation_Private.h"
#include <objc/runtime.h>

@implementation NSXPCInterface {
  NSMutableDictionary *_classes, *_interfaces;
}
+ (NSXPCInterface *)interfaceWithProtocol:(Protocol *)protocol {
  NSXPCInterface *i = [self new];
  i.protocol = protocol;
  return i;
}
static NSString *place(SEL sel, NSUInteger arg, BOOL reply) {
  return [NSString stringWithFormat:@"%s %lu %d", sel_getName(sel), (unsigned long)arg, reply];
}
- (void)setClasses:(NSSet<Class> *)classes forSelector:(SEL)sel argumentIndex:(NSUInteger)arg ofReply:(BOOL)reply {
  if (!_classes) _classes = [NSMutableDictionary new];
  _classes[place(sel, arg, reply)] = classes;
}
- (NSSet<Class> *)classesForSelector:(SEL)sel argumentIndex:(NSUInteger)arg ofReply:(BOOL)reply {
  return _classes[place(sel, arg, reply)] ?: [NSSet set];
}
- (void)setInterface:(NSXPCInterface *)i forSelector:(SEL)sel argumentIndex:(NSUInteger)arg ofReply:(BOOL)reply {
  if (!_interfaces) _interfaces = [NSMutableDictionary new];
  _interfaces[place(sel, arg, reply)] = i;
}
- (NSXPCInterface *)interfaceForSelector:(SEL)sel argumentIndex:(NSUInteger)arg ofReply:(BOOL)reply {
  return _interfaces[place(sel, arg, reply)];
}
@end
@implementation NSXPCListenerEndpoint
@end

@interface NSXPCConnection ()
- (void)_apxFailed:(void (^)(NSError *))handler;
@end
@interface ApxXPCProxy : NSProxy { @public __strong NSXPCConnection *_connection; void (^_handler)(NSError *); }
@end
@implementation ApxXPCProxy
- (BOOL)conformsToProtocol:(Protocol *)p {
  Protocol *own = _connection.remoteObjectInterface.protocol;
  return own && protocol_conformsToProtocol(own, p);
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
  Protocol *p = _connection.remoteObjectInterface.protocol;
  struct objc_method_description d = protocol_getMethodDescription(p, sel, YES, YES);
  if (!d.types) d = protocol_getMethodDescription(p, sel, NO, YES);
  return d.types ? [NSMethodSignature signatureWithObjCTypes:d.types] : nil;
}
- (BOOL)respondsToSelector:(SEL)sel { return [self methodSignatureForSelector:sel] != nil; }
- (void)forwardInvocation:(NSInvocation *)call { [_connection _apxFailed:_handler]; }
@end

@implementation NSXPCConnection {
  dispatch_queue_t _queue;
  BOOL _invalid, _started;
}
@synthesize endpoint = _endpoint, serviceName = _serviceName;
- (instancetype)initWithListenerEndpoint:(NSXPCListenerEndpoint *)endpoint {
  if ((self = [super init])) {
    _endpoint = endpoint;
    _queue = dispatch_queue_create("NSXPCConnection", NULL);
    apx_gap("NSXPCConnection: there is no other process to connect to");
  }
  return self;
}
- (instancetype)initWithMachServiceName:(NSString *)name options:(NSUInteger)options {  // documented for macOS; apps for iOS try it too
  if ((self = [self initWithListenerEndpoint:[NSXPCListenerEndpoint new]])) _serviceName = [name copy];
  return self;
}
- (id)remoteObjectProxy { return [self remoteObjectProxyWithErrorHandler:nil]; }
- (id)remoteObjectProxyWithErrorHandler:(void (^)(NSError *))handler {
  ApxXPCProxy *p = [ApxXPCProxy alloc];
  p->_connection = self;
  p->_handler = [handler copy];
  return p;
}
- (id)synchronousRemoteObjectProxyWithErrorHandler:(void (^)(NSError *))handler { return [self remoteObjectProxyWithErrorHandler:handler]; }
- (void)_apxFailed:(void (^)(NSError *))handler {
  NSError *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSXPCConnectionInvalid
                                   userInfo:@{NSDebugDescriptionErrorKey:@"The connection was invalidated: there is no such service."}];
  dispatch_async(_queue, ^{ if (handler) handler(error); });
  [self invalidate];
}
- (void)activate { [self resume]; }
- (void)resume { _started = YES; }
- (void)suspend {}
- (void)invalidate {
  @synchronized (self) {
    if (_invalid) return;
    _invalid = YES;
  }
  dispatch_async(_queue, ^{
    if (self.invalidationHandler) self.invalidationHandler();
    self.invalidationHandler = self.interruptionHandler = nil;
  });
}
- (void)scheduleSendBarrierBlock:(void (^)(void))block { dispatch_async(_queue, block); }
@end

@implementation NSXPCListener
+ (NSXPCListener *)serviceListener { return [self anonymousListener]; }
+ (NSXPCListener *)anonymousListener {
  apx_gap("NSXPCListener: nobody can connect to it");
  return [self new];
}
@synthesize endpoint = _endpoint;
- (NSXPCListenerEndpoint *)endpoint {
  @synchronized (self) { return _endpoint ?: (_endpoint = [NSXPCListenerEndpoint new]); }
}
- (void)activate {}
- (void)resume {}
- (void)suspend {}
- (void)invalidate {}
@end
