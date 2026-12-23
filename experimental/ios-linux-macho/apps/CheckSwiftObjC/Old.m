#import "CheckSwiftObjC-Bridging-Header.h"
#import "CheckSwiftObjC-Swift.h"
#import <objc/runtime.h>

static int made;
@implementation OldAnimal {
  double hidden[3];
}
- (instancetype)initWithLegs:(int)n { if ((self = [super init])) { legs = n; hidden[2] = 7; made++; } return self; }
- (instancetype)init { return [self initWithLegs:4]; }
- (int)legs { return legs; }
- (int)noise { return 1; }
- (int)twiceTheNoise { return 2 * [self noise]; }
- (NSInteger)ask:(NSInteger)n {
  if ([self.delegate respondsToSelector:@selector(didFinish:)]) [self.delegate didFinish:self];
  return [self.delegate valueFor:n];
}
- (void)each:(void (^)(NSInteger, id))block { for (NSInteger i = 0; i < 3; i++) block(i, self); }
+ (int)made { return made; }
@end

@interface Robot (FromObjC)
- (NSInteger)serialPlusOne;
@end
@implementation Robot (FromObjC)
- (NSInteger)serialPlusOne { return self.serial + 1; }
@end

@interface Watcher : NSObject { @public int changes; NSInteger last; }
@end
@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)o change:(NSDictionary *)change context:(void *)context {
  changes++;
  last = [change[NSKeyValueChangeNewKey] integerValue];
}
@end

#define OK(c) expect_c((c) ? 1 : 0, #c)
int checks_in_objc(void) {
  int before = [OldAnimal made];
  Robot *r = [[Robot alloc] initWithSerial:41];
  OK(r.serial == 41 && [r serialPlusOne] == 42);
  OK([r noise] == 10 && [r twiceTheNoise] == 20 && r.legs == 2);
  OK([Robot made] == before + 1 && [Robot count] >= 1);
  OK([r isKindOfClass:OldAnimal.class] && [r respondsToSelector:@selector(describeWithTimes:)] && ![r respondsToSelector:@selector(hidden)]);
  OK([r describeWithTimes:3] == 123);
  OK([NSStringFromClass(r.class) isEqual:@"CheckSwiftObjC.Robot"] && NSClassFromString(@"CheckSwiftObjC.Robot") == r.class);
  OK([NSStringFromClass(SwiftNamed.class) isEqual:@"SwiftNamed"] && NSClassFromString(@"SwiftNamed") == SwiftNamed.class);
  OK([NSStringFromProtocol(@protocol(Talker)) isEqual:@"CheckSwiftObjC.Talker"] && NSProtocolFromString(@"CheckSwiftObjC.Talker") == @protocol(Talker));
  OK([r conformsToProtocol:@protocol(Talker)] && [Robot conformsToProtocol:@protocol(OldDelegate)]);
  OK(class_getInstanceVariable(Robot.class, "number") && ivar_getOffset(class_getInstanceVariable(Robot.class, "number")) >= (ptrdiff_t)class_getInstanceSize(OldAnimal.class));

  // Key-value coding and observing, which makes a subclass of the Swift class.
  [r setValue:@12 forKey:@"serial"];
  OK([[r valueForKey:@"serial"] integerValue] == 12);
  Watcher *w = [Watcher new];
  [r addObserver:w forKeyPath:@"level" options:NSKeyValueObservingOptionNew context:NULL];
  r.level = 5;
  [r raiseFromSwift];
  OK(w->changes == 2 && w->last == 6 && r.class == Robot.class);
  [r removeObserver:w forKeyPath:@"level"];
  r.level = 0;
  OK(w->changes == 2);

  __weak Robot *watch;
  __block int fallen = 0;
  @autoreleasepool {
    r = [[Robot alloc] initWithSerial:1];
    r.onEnd = ^{ fallen++; };
    watch = r;
    OK(watch == r);
    r = nil;
  }
  OK(watch == nil && fallen == 1);
  NSArray *made3 = [Robot make:3];
  OK(made3.count == 3 && ((Robot *)made3[2]).serial == 2);
  return 0;
}

// An object of a Swift class that has no Objective-C class above it, in the hands of the Objective-C runtime.
int uses_native_object(id object) {
  static char key;
  @autoreleasepool {
    __weak id weak = object;
    OK(weak == object);
    objc_setAssociatedObject(object, &key, [[Robot alloc] initWithSerial:1], OBJC_ASSOCIATION_RETAIN);
    OK([objc_getAssociatedObject(object, &key) serial] == 1);
    NSArray *a = @[object, object];
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:object forKey:@1];
    OK([a indexOfObject:object] == 0 && d[@1] == object && [[NSSet setWithArray:a] count] == 1);
    OK([object isEqual:object] && [object hash] == [object hash] && [[object description] length] > 0 && ![object isProxy]);
    OK([object isKindOfClass:[object class]] && [object respondsToSelector:@selector(hash)]);
    void (^b)(void) = ^{ (void)[object hash]; };
    dispatch_sync(dispatch_get_global_queue(0, 0), b);
  }
  return 0;
}
