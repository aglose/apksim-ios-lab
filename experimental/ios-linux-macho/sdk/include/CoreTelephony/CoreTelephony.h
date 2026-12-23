#ifndef APX_CORETELEPHONY_H
#define APX_CORETELEPHONY_H
#import <Foundation/Foundation.h>
// A phone without a SIM card.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CTRadioAccessTechnologyGPRS,
    *const CTRadioAccessTechnologyEdge, *const CTRadioAccessTechnologyWCDMA,
                                            *const CTRadioAccessTechnologyHSDPA,
                                                *const CTRadioAccessTechnologyHSUPA,
                                                    *const CTRadioAccessTechnologyCDMA1x,
                                                        *const CTRadioAccessTechnologyLTE,
                                                            *const CTRadioAccessTechnologyNR,
                                                                *const CTRadioAccessTechnologyNRNSA;
FOUNDATION_EXPORT NSNotificationName const CTServiceRadioAccessTechnologyDidChangeNotification;
@interface CTCarrier : NSObject
@property (nonatomic, readonly, nullable) NSString *carrierName;
@property (nonatomic, readonly, nullable) NSString *mobileCountryCode;
@property (nonatomic, readonly, nullable) NSString *mobileNetworkCode;
@property (nonatomic, readonly, nullable) NSString *isoCountryCode;
@property (nonatomic, readonly) BOOL allowsVOIP;
@end
@interface CTTelephonyNetworkInfo : NSObject
@property (readonly, nullable) NSDictionary<NSString *, CTCarrier *> *serviceSubscriberCellularProviders;
@property (readonly, nullable) CTCarrier *subscriberCellularProvider;
@property (nonatomic, readonly, nullable) NSDictionary<NSString *, NSString *> *serviceCurrentRadioAccessTechnology;
@property (nonatomic, readonly, nullable) NSString *currentRadioAccessTechnology;
@property (nonatomic, readonly, nullable) NSString *dataServiceIdentifier;
@end
NS_ASSUME_NONNULL_END
#endif
