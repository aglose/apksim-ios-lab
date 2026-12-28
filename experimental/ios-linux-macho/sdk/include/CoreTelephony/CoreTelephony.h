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
FOUNDATION_EXPORT NSString *const CTRadioAccessTechnologyCDMAEVDORev0, *const CTRadioAccessTechnologyCDMAEVDORevA,
    *const CTRadioAccessTechnologyCDMAEVDORevB, *const CTRadioAccessTechnologyeHRPD;
FOUNDATION_EXPORT NSString *const CTCallStateDialing, *const CTCallStateIncoming, *const CTCallStateConnected,
    *const CTCallStateDisconnected;
FOUNDATION_EXPORT NSNotificationName const CTRadioAccessTechnologyDidChangeNotification, CTSubscriberTokenRefreshed;
typedef NS_ENUM(NSUInteger, CTCellularPlanProvisioningAddPlanResult) {
  CTCellularPlanProvisioningAddPlanResultFail,
  CTCellularPlanProvisioningAddPlanResultSuccess,
  CTCellularPlanProvisioningAddPlanResultUnknown,
  CTCellularPlanProvisioningAddPlanResultCancel,
};
typedef NS_ENUM(NSUInteger, CTCellularDataRestrictedState) {
  kCTCellularDataNotRestricted NS_SWIFT_NAME(notRestricted),
  kCTCellularDataRestricted NS_SWIFT_NAME(restricted),
  kCTCellularDataRestrictedStateUnknown NS_SWIFT_NAME(restrictedStateUnknown),
};
typedef void (^CellularDataRestrictionDidUpdateNotifier)(CTCellularDataRestrictedState state);
@class CTSubscriber, CTTelephonyNetworkInfo;
@protocol CTTelephonyNetworkInfoDelegate <NSObject>
@optional
- (void)dataServiceIdentifierDidChange:(NSString *)identifier;
@end
@protocol CTSubscriberDelegate <NSObject>
- (void)subscriberTokenRefreshed:(CTSubscriber *)subscriber;
@end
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
@property (weak, nullable) id<CTTelephonyNetworkInfoDelegate> delegate;
@property (nonatomic, copy, nullable) void (^subscriberCellularProviderDidUpdateNotifier)(CTCarrier *carrier);
@property (nonatomic, copy, nullable) void (^serviceSubscriberCellularProvidersDidUpdateNotifier)(NSString *service);
@end
@interface CTCellularPlanProvisioningRequest : NSObject <NSSecureCoding>
@property (nonatomic, copy) NSString *address;
@property (nonatomic, copy, nullable) NSString *matchingID;
@property (nonatomic, copy, nullable) NSString *OID NS_SWIFT_NAME(oid);
@property (nonatomic, copy, nullable) NSString *confirmationCode;
@property (nonatomic, copy, nullable) NSString *ICCID NS_SWIFT_NAME(iccid);
@property (nonatomic, copy, nullable) NSString *EID NS_SWIFT_NAME(eid);
@end
@interface CTCellularPlanProvisioning : NSObject
- (BOOL)supportsCellularPlan;
@property (nonatomic, readonly) BOOL supportsEmbeddedSIM;
- (void)addPlanWith:(CTCellularPlanProvisioningRequest *)request
    completionHandler:(void (^)(CTCellularPlanProvisioningAddPlanResult result))completionHandler
    NS_SWIFT_NAME(addPlan(with:completionHandler:));
@end
@interface CTSubscriber : NSObject
@property (nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly, nullable) NSData *carrierToken;
@property (nonatomic, weak, nullable) id<CTSubscriberDelegate> delegate;
- (BOOL)refreshCarrierToken;
@property (readonly, getter=isSIMInserted) BOOL SIMInserted;
@end
@interface CTSubscriberInfo : NSObject
+ (NSArray<CTSubscriber *> *)subscribers;
+ (CTSubscriber *)subscriber;
@end
@interface CTCellularData : NSObject
@property (nonatomic, readonly) CTCellularDataRestrictedState restrictedState;
@property (copy, nullable) CellularDataRestrictionDidUpdateNotifier cellularDataRestrictionDidUpdateNotifier;
@end
// The calls of the phone and of apps with CallKit
@interface CTCall : NSObject
@property (nonatomic, copy, readonly) NSString *callState;
@property (nonatomic, copy, readonly) NSString *callID;
@end
@interface CTCallCenter : NSObject
@property (nonatomic, copy, nullable) void (^callEventHandler)(CTCall *call);
@property (readonly, copy, nullable) NSSet<CTCall *> *currentCalls;
@end
NS_ASSUME_NONNULL_END
#endif
