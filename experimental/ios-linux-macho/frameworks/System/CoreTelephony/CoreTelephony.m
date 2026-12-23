#import <CoreTelephony/CoreTelephony.h>
#define T(name) NSString *const CTRadioAccessTechnology##name = @"CTRadioAccessTechnology" #name;
T(GPRS)
T(Edge) T(WCDMA) T(HSDPA) T(HSUPA) T(CDMA1x) T(LTE) T(NR) T(NRNSA) NSNotificationName const
    CTServiceRadioAccessTechnologyDidChangeNotification = @"CTServiceRadioAccessTechnologyDidChangeNotification";
@implementation CTCarrier
@end
@implementation CTTelephonyNetworkInfo
- (NSDictionary *)serviceSubscriberCellularProviders { return nil; }
- (CTCarrier *)subscriberCellularProvider { return nil; }
- (NSDictionary *)serviceCurrentRadioAccessTechnology { return nil; }
- (NSString *)currentRadioAccessTechnology { return nil; }
- (NSString *)dataServiceIdentifier { return nil; }
@end
