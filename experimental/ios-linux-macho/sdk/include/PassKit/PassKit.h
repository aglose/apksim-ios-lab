#ifndef APX_PASSKIT_H
#define APX_PASSKIT_H
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN

typedef NSString *PKPaymentNetwork NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString *PKContactField NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkAmex;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkDiscover;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkMaestro;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkMasterCard;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkVisa;
FOUNDATION_EXPORT PKContactField const PKContactFieldEmailAddress;
FOUNDATION_EXPORT PKContactField const PKContactFieldPostalAddress;
FOUNDATION_EXPORT NSString *const PKPaymentErrorPostalAddressUserInfoKey;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkBancontact;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkCartesBancaires;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkChinaUnionPay;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkDankort;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkEftpos;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkElectron;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkElo;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkGirocard;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkIDCredit;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkInterac;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkJCB;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkMada;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkMir;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkPagoBancomat;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkPrivateLabel;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkQuicPay;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkSuica;
FOUNDATION_EXPORT PKPaymentNetwork const PKPaymentNetworkVPay;

typedef NS_OPTIONS(NSUInteger, PKMerchantCapability) {
  PKMerchantCapability3DS = 1, PKMerchantCapabilityEMV = 2, PKMerchantCapabilityCredit = 4, PKMerchantCapabilityDebit = 8
};
typedef NS_ENUM(NSInteger, PKPaymentSummaryItemType) { PKPaymentSummaryItemTypeFinal, PKPaymentSummaryItemTypePending };
typedef NS_ENUM(NSInteger, PKPaymentAuthorizationStatus) { PKPaymentAuthorizationStatusSuccess, PKPaymentAuthorizationStatusFailure };
typedef NS_ENUM(NSInteger, PKPaymentButtonType) { PKPaymentButtonTypePlain, PKPaymentButtonTypeBuy, PKPaymentButtonTypeSetUp, PKPaymentButtonTypeInStore, PKPaymentButtonTypeDonate };
typedef NS_ENUM(NSInteger, PKPaymentButtonStyle) { PKPaymentButtonStyleWhite, PKPaymentButtonStyleWhiteOutline, PKPaymentButtonStyleBlack, PKPaymentButtonStyleAutomatic };

@interface PKPaymentSummaryItem : NSObject
@property(nonatomic, copy) NSString *label;
@property(nonatomic, copy) NSDecimalNumber *amount;
@property(nonatomic) PKPaymentSummaryItemType type;
+ (instancetype)summaryItemWithLabel:(NSString *)label amount:(NSDecimalNumber *)amount;
+ (instancetype)summaryItemWithLabel:(NSString *)label amount:(NSDecimalNumber *)amount type:(PKPaymentSummaryItemType)type;
@end

@interface PKRecurringPaymentSummaryItem : PKPaymentSummaryItem
@property(nonatomic, copy, nullable) NSDate *startDate, *endDate;
@property(nonatomic) NSCalendarUnit intervalUnit;
@property(nonatomic) NSInteger intervalCount;
@end

@interface PKRecurringPaymentRequest : NSObject
@property(nonatomic, copy) NSString *paymentDescription;
@property(nonatomic, strong) PKRecurringPaymentSummaryItem *regularBilling;
@property(nonatomic, strong, nullable) PKRecurringPaymentSummaryItem *trialBilling;
@property(nonatomic, copy, nullable) NSString *billingAgreement;
@property(nonatomic, copy) NSURL *managementURL;
@property(nonatomic, copy, nullable) NSURL *tokenNotificationURL;
- (instancetype)initWithPaymentDescription:(NSString *)description regularBilling:(PKRecurringPaymentSummaryItem *)billing
                            managementURL:(NSURL *)url;
@end

@interface PKPaymentRequest : NSObject
+ (NSArray<PKPaymentNetwork> *)availableNetworks;
@property(nonatomic, copy) NSString *merchantIdentifier, *countryCode, *currencyCode;
@property(nonatomic) PKMerchantCapability merchantCapabilities;
@property(nonatomic, copy) NSArray<PKPaymentNetwork> *supportedNetworks;
@property(nonatomic, copy) NSArray<PKPaymentSummaryItem *> *paymentSummaryItems;
@property(nonatomic, copy, nullable) NSSet<PKContactField> *requiredBillingContactFields, *requiredShippingContactFields;
@property(nonatomic, copy, nullable) NSData *applicationData;
@property(nonatomic, strong, nullable) PKRecurringPaymentRequest *recurringPaymentRequest;
@end

@interface PKPayment : NSObject  // what somebody authorized: nobody can here
@end
@interface PKPaymentAuthorizationResult : NSObject
@property(nonatomic) PKPaymentAuthorizationStatus status;
@property(nonatomic, copy, nullable) NSArray<NSError *> *errors;
- (instancetype)initWithStatus:(PKPaymentAuthorizationStatus)status errors:(nullable NSArray<NSError *> *)errors;
@end

@interface PKPaymentMerchantSession : NSObject
- (instancetype)initWithDictionary:(NSDictionary *)dictionary;
@end

@interface PKPaymentRequestMerchantSessionUpdate : NSObject
@property(nonatomic) PKPaymentAuthorizationStatus status;
@property(nonatomic, strong, nullable) PKPaymentMerchantSession *session;
- (instancetype)initWithStatus:(PKPaymentAuthorizationStatus)status merchantSession:(nullable PKPaymentMerchantSession *)session;
@end

@interface PKPaymentAuthorizationController : NSObject
+ (BOOL)canMakePayments;
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray<PKPaymentNetwork> *)networks;
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray<PKPaymentNetwork> *)networks capabilities:(PKMerchantCapability)capabilities;
- (instancetype)initWithPaymentRequest:(PKPaymentRequest *)request;
@property(nonatomic, weak, nullable) id delegate;
- (void)presentWithCompletion:(void (^_Nullable)(BOOL success))completion;
- (void)dismissWithCompletion:(void (^_Nullable)(void))completion;
@end

@interface PKPaymentAuthorizationViewController : UIViewController
+ (BOOL)canMakePayments;
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray<PKPaymentNetwork> *)networks;
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray<PKPaymentNetwork> *)networks capabilities:(PKMerchantCapability)capabilities;
- (nullable instancetype)initWithPaymentRequest:(PKPaymentRequest *)request;
@property(nonatomic, weak, nullable) id delegate;
@end

@interface PKPaymentButton : UIControl
@property(nonatomic) CGFloat cornerRadius;
+ (instancetype)buttonWithType:(PKPaymentButtonType)type style:(PKPaymentButtonStyle)style;
- (instancetype)initWithPaymentButtonType:(PKPaymentButtonType)type paymentButtonStyle:(PKPaymentButtonStyle)style;
@end
NS_ASSUME_NONNULL_END
#endif
