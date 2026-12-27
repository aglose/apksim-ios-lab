#import <CoreTelephony/CoreTelephony.h>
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
