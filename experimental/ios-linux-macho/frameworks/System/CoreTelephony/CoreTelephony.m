#import <CoreTelephony/CoreTelephony.h>
#import "../CallKit/CallKit_Private.h"
#define T(name) NSString *const CTRadioAccessTechnology##name = @"CTRadioAccessTechnology" #name;
T(GPRS)
T(Edge) T(WCDMA) T(HSDPA) T(HSUPA) T(CDMA1x) T(LTE) T(NR) T(NRNSA) NSNotificationName const
    CTServiceRadioAccessTechnologyDidChangeNotification = @"CTServiceRadioAccessTechnologyDidChangeNotification";
NSString *const CTRadioAccessTechnologyCDMAEVDORev0 = @"CTRadioAccessTechnologyCDMAEVDORev0",
                *const CTRadioAccessTechnologyCDMAEVDORevA = @"CTRadioAccessTechnologyCDMAEVDORevA",
                *const CTRadioAccessTechnologyCDMAEVDORevB = @"CTRadioAccessTechnologyCDMAEVDORevB",
                *const CTRadioAccessTechnologyeHRPD = @"CTRadioAccessTechnologyeHRPD";
NSString *const CTCallStateDialing = @"CTCallStateDialing", *const CTCallStateIncoming = @"CTCallStateIncoming",
                *const CTCallStateConnected = @"CTCallStateConnected",
                *const CTCallStateDisconnected = @"CTCallStateDisconnected";
NSString *const CTRadioAccessTechnologyDidChangeNotification = @"CTRadioAccessTechnologyDidChangeNotification",
                *const CTSubscriberTokenRefreshed = @"CTSubscriberTokenRefreshed";
@implementation CTCarrier
@end
@implementation CTTelephonyNetworkInfo
- (NSDictionary *)serviceSubscriberCellularProviders { return nil; }
- (CTCarrier *)subscriberCellularProvider { return nil; }
- (NSDictionary *)serviceCurrentRadioAccessTechnology { return nil; }
- (NSString *)currentRadioAccessTechnology { return nil; }
- (NSString *)dataServiceIdentifier { return nil; }
@end

// ---- No SIM card, and no way to add a plan ----
@implementation CTCellularPlanProvisioningRequest
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
  if ((self = [super init])) _address = @"";
  return self;
}
static NSArray<NSString *> *fields(void) { return @[ @"address", @"matchingID", @"OID", @"confirmationCode", @"ICCID", @"EID" ]; }
- (void)encodeWithCoder:(NSCoder *)coder {
  for (NSString *k in fields()) [coder encodeObject:[self valueForKey:k] forKey:k];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  if ((self = [self init])) for (NSString *k in fields()) {
    NSString *v = [coder decodeObjectOfClass:[NSString class] forKey:k];
    if (v) [self setValue:v forKey:k];
  }
  return self;
}
@end
@implementation CTCellularPlanProvisioning
- (BOOL)supportsCellularPlan { return NO; }
- (BOOL)supportsEmbeddedSIM { return NO; }
- (void)addPlanWith:(CTCellularPlanProvisioningRequest *)request
    completionHandler:(void (^)(CTCellularPlanProvisioningAddPlanResult))completion {
  ApxOnMain(^{ completion(CTCellularPlanProvisioningAddPlanResultFail); });
}
@end
@implementation CTSubscriber
- (NSString *)identifier { return @""; }
- (NSData *)carrierToken { return nil; }
- (BOOL)refreshCarrierToken { return NO; }
- (BOOL)isSIMInserted { return NO; }
@end
@implementation CTSubscriberInfo
+ (NSArray<CTSubscriber *> *)subscribers { return @[]; }
+ (CTSubscriber *)subscriber { return [CTSubscriber new]; }
@end
@implementation CTCellularData
@synthesize cellularDataRestrictionDidUpdateNotifier = _notifier;
- (CellularDataRestrictionDidUpdateNotifier)cellularDataRestrictionDidUpdateNotifier {
  @synchronized(self) { return _notifier; }
}
// UNDOCUMENTED: what a phone without a SIM card says. Here nobody has restricted the app.
- (CTCellularDataRestrictedState)restrictedState { return kCTCellularDataNotRestricted; }
- (void)setCellularDataRestrictionDidUpdateNotifier:(CellularDataRestrictionDidUpdateNotifier)notifier {
  @synchronized(self) { _notifier = [notifier copy]; }
  if (notifier) dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ notifier(kCTCellularDataNotRestricted); });
}
@end

// ---- Calls: those of CallKit ----
@interface CTCall ()
- (instancetype)initApxCall:(ApxCall *)call;
@end
@implementation CTCall
- (instancetype)initApxCall:(ApxCall *)call {
  if ((self = [super init])) {
    _callID = call->_uuid.UUIDString;
    _callState = call->_ended ? CTCallStateDisconnected : call->_connected ? CTCallStateConnected
                 : call->_outgoing ? CTCallStateDialing : CTCallStateIncoming;
  }
  return self;
}
- (BOOL)isEqual:(id)other { return [other isKindOfClass:[CTCall class]] && [[other callID] isEqualToString:_callID]; }
- (NSUInteger)hash { return _callID.hash; }
@end
@implementation CTCallCenter {
  id _observer;
}
- (instancetype)init {
  if ((self = [super init])) {
    __weak CTCallCenter *weak = self;
    _observer = [[NSNotificationCenter defaultCenter] addObserverForName:ApxCallsChanged object:nil queue:nil
                                                              usingBlock:^(NSNotification *n) {
      void (^handler)(CTCall *) = weak.callEventHandler;
      ApxCallsLock();
      CTCall *call = [[CTCall alloc] initApxCall:n.object];
      ApxCallsUnlock();
      if (handler) dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{ handler(call); });
    }];
  }
  return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:_observer]; }
- (NSSet<CTCall *> *)currentCalls {
  NSMutableSet *all = [NSMutableSet set];
  ApxCallsLock();
  for (ApxCall *c in ApxCallsNow()) [all addObject:[[CTCall alloc] initApxCall:c]];
  ApxCallsUnlock();
  return all.count ? all : nil;
}
@end
