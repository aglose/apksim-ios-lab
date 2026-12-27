#ifndef APX_STOREKIT_H
#define APX_STOREKIT_H
#import <UIKit/UIKit.h>
// A store without products: requests answer that every identifier is invalid, and payments fail.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const SKErrorDomain;
typedef NS_ENUM(NSInteger, SKErrorCode) {
  SKErrorUnknown,
  SKErrorClientInvalid,
  SKErrorPaymentCancelled,
  SKErrorPaymentInvalid,
  SKErrorPaymentNotAllowed,
  SKErrorStoreProductNotAvailable,
  SKErrorCloudServicePermissionDenied,
  SKErrorCloudServiceNetworkConnectionFailed,
  SKErrorCloudServiceRevoked,
};
// Metadata supplied by the store. The runner does not vend products or offers.
typedef NS_ENUM(NSUInteger, SKProductPeriodUnit) {
  SKProductPeriodUnitDay, SKProductPeriodUnitWeek, SKProductPeriodUnitMonth, SKProductPeriodUnitYear
} NS_SWIFT_NAME(SKProduct.PeriodUnit);
typedef NS_ENUM(NSUInteger, SKProductDiscountType) {
  SKProductDiscountTypeIntroductory, SKProductDiscountTypeSubscription
} NS_SWIFT_NAME(SKProductDiscount.Type);
typedef NS_ENUM(NSUInteger, SKProductDiscountPaymentMode) {
  SKProductDiscountPaymentModePayAsYouGo, SKProductDiscountPaymentModePayUpFront, SKProductDiscountPaymentModeFreeTrial
} NS_SWIFT_NAME(SKProductDiscount.PaymentMode);
@interface SKProductSubscriptionPeriod : NSObject
@property (nonatomic, readonly) NSUInteger numberOfUnits;
@property (nonatomic, readonly) SKProductPeriodUnit unit;
@end
@interface SKProductDiscount : NSObject
@property (nonatomic, readonly, nullable) NSString *identifier;
@property (nonatomic, readonly) SKProductDiscountType type;
@property (nonatomic, readonly) NSDecimalNumber *price;
@property (nonatomic, readonly) NSLocale *priceLocale;
@property (nonatomic, readonly) SKProductDiscountPaymentMode paymentMode;
@property (nonatomic, readonly) NSUInteger numberOfPeriods;
@property (nonatomic, readonly) SKProductSubscriptionPeriod *subscriptionPeriod;
@end
@interface SKProduct : NSObject
@property (nonatomic, readonly, nullable) SKProductSubscriptionPeriod *subscriptionPeriod;
@property (nonatomic, readonly, nullable) NSString *subscriptionGroupIdentifier;
@property (nonatomic, readonly, nullable) SKProductDiscount *introductoryPrice;
@property (nonatomic, readonly) NSArray<SKProductDiscount *> *discounts;
@property (nonatomic, readonly) NSString *localizedDescription;
@property (nonatomic, readonly) NSString *localizedTitle;
@property (nonatomic, readonly) NSDecimalNumber *price;
@property (nonatomic, readonly) NSLocale *priceLocale;
@property (nonatomic, readonly) NSString *productIdentifier;
@end
@class SKRequest, SKProductsRequest;
@protocol SKRequestDelegate <NSObject>
@optional
- (void)requestDidFinish:(SKRequest *)request;
- (void)request:(SKRequest *)request didFailWithError:(NSError *)error;
@end
@interface SKRequest : NSObject
@property (nonatomic, weak, nullable) id<SKRequestDelegate> delegate;
- (void)start;
- (void)cancel;
@end
@interface SKProductsResponse : NSObject
@property (nonatomic, readonly) NSArray<SKProduct *> *products;
@property (nonatomic, readonly) NSArray<NSString *> *invalidProductIdentifiers;
@end
@protocol SKProductsRequestDelegate <SKRequestDelegate>
@required
- (void)productsRequest:(SKProductsRequest *)request didReceiveResponse:(SKProductsResponse *)response;
@end
@interface SKProductsRequest : SKRequest
- (instancetype)initWithProductIdentifiers:(NSSet<NSString *> *)productIdentifiers;
@property (nonatomic, weak, nullable) id<SKProductsRequestDelegate> delegate;
@end
@interface SKReceiptRefreshRequest : SKRequest
- (instancetype)initWithReceiptProperties:(nullable NSDictionary<NSString *, id> *)properties;
@end
@interface SKPaymentDiscount : NSObject <NSCopying>
- (instancetype)initWithIdentifier:(NSString *)identifier keyIdentifier:(NSString *)keyIdentifier
                             nonce:(NSUUID *)nonce signature:(NSString *)signature timestamp:(NSNumber *)timestamp;
@property (nonatomic, copy, readonly) NSString *identifier, *keyIdentifier, *signature;
@property (nonatomic, copy, readonly) NSUUID *nonce;
@property (nonatomic, copy, readonly) NSNumber *timestamp;
@end
@interface SKPayment : NSObject <NSCopying, NSMutableCopying>
@property (nonatomic, copy, readonly, nullable) SKPaymentDiscount *paymentDiscount;
+ (instancetype)paymentWithProduct:(SKProduct *)product;
@property (nonatomic, copy, readonly) NSString *productIdentifier;
@property (nonatomic, copy, readonly, nullable) NSString *applicationUsername;
@property (nonatomic, readonly) NSInteger quantity;
@end
@interface SKMutablePayment : SKPayment
@property (nonatomic, copy, nullable) SKPaymentDiscount *paymentDiscount;
@property (nonatomic, copy) NSString *productIdentifier;
@property (nonatomic, copy, nullable) NSString *applicationUsername;
@property (nonatomic) NSInteger quantity;
@end
typedef NS_ENUM(NSInteger, SKPaymentTransactionState) {
  SKPaymentTransactionStatePurchasing,
  SKPaymentTransactionStatePurchased,
  SKPaymentTransactionStateFailed,
  SKPaymentTransactionStateRestored,
  SKPaymentTransactionStateDeferred,
};
@interface SKPaymentTransaction : NSObject
@property (nonatomic, readonly, nullable) NSError *error;
@property (nonatomic, readonly, nullable) SKPaymentTransaction *originalTransaction;
@property (nonatomic, readonly) SKPayment *payment;
@property (nonatomic, readonly, nullable) NSDate *transactionDate;
@property (nonatomic, readonly, nullable) NSString *transactionIdentifier;
@property (nonatomic, readonly) SKPaymentTransactionState transactionState;
@end
@class SKPaymentQueue;
@protocol SKPaymentTransactionObserver <NSObject>
@required
- (void)paymentQueue:(SKPaymentQueue *)queue updatedTransactions:(NSArray<SKPaymentTransaction *> *)transactions;
@optional
- (void)paymentQueue:(SKPaymentQueue *)queue removedTransactions:(NSArray<SKPaymentTransaction *> *)transactions;
- (void)paymentQueue:(SKPaymentQueue *)queue restoreCompletedTransactionsFailedWithError:(NSError *)error;
- (void)paymentQueueRestoreCompletedTransactionsFinished:(SKPaymentQueue *)queue;
- (BOOL)paymentQueue:(SKPaymentQueue *)queue shouldAddStorePayment:(SKPayment *)payment forProduct:(SKProduct *)product;
@end
@interface SKPaymentQueue : NSObject
+ (instancetype)defaultQueue;
+ (BOOL)canMakePayments;
@property (nonatomic, readonly) NSArray<SKPaymentTransaction *> *transactions;
@property (nonatomic, readonly) NSArray<id<SKPaymentTransactionObserver>> *transactionObservers;
- (void)addPayment:(SKPayment *)payment NS_SWIFT_NAME(add(_:));
- (void)restoreCompletedTransactions;
- (void)restoreCompletedTransactionsWithApplicationUsername:(nullable NSString *)username;
- (void)finishTransaction:(SKPaymentTransaction *)transaction;
- (void)addTransactionObserver:(id<SKPaymentTransactionObserver>)observer NS_SWIFT_NAME(add(_:));
- (void)removeTransactionObserver:(id<SKPaymentTransactionObserver>)observer NS_SWIFT_NAME(remove(_:));
@end
@interface SKStoreReviewController : NSObject
+ (void)requestReview;
+ (void)requestReviewInScene:(UIWindowScene *)windowScene;
@end
FOUNDATION_EXPORT NSString *const SKStoreProductParameterITunesItemIdentifier;
FOUNDATION_EXPORT NSString *const SKStoreProductParameterAffiliateToken, *const SKStoreProductParameterCampaignToken,
    *const SKStoreProductParameterProviderToken, *const SKStoreProductParameterAdvertisingPartnerToken,
    *const SKStoreProductParameterCustomProductPageIdentifier, *const SKStoreProductParameterProductIdentifier,
    *const SKStoreProductParameterAdNetworkAttributionSignature,
    *const SKStoreProductParameterAdNetworkCampaignIdentifier, *const SKStoreProductParameterAdNetworkIdentifier,
    *const SKStoreProductParameterAdNetworkNonce, *const SKStoreProductParameterAdNetworkSourceAppStoreIdentifier,
    *const SKStoreProductParameterAdNetworkSourceIdentifier, *const SKStoreProductParameterAdNetworkTimestamp,
    *const SKStoreProductParameterAdNetworkVersion;
FOUNDATION_EXPORT NSString *const SKReceiptPropertyIsExpired, *const SKReceiptPropertyIsRevoked,
    *const SKReceiptPropertyIsVolumePurchase;
FOUNDATION_EXPORT NSString *const SKAdNetworkCoarseConversionValueHigh, *const SKAdNetworkCoarseConversionValueMedium,
    *const SKAdNetworkCoarseConversionValueLow;
FOUNDATION_EXPORT NSString *const SKCloudServiceSetupOptionsActionKey,
    *const SKCloudServiceSetupOptionsAffiliateTokenKey, *const SKCloudServiceSetupOptionsCampaignTokenKey,
    *const SKCloudServiceSetupOptionsITunesItemIdentifierKey, *const SKCloudServiceSetupOptionsMessageIdentifierKey,
    *const SKCloudServiceSetupActionSubscribe, *const SKCloudServiceSetupMessageIdentifierAddMusic,
    *const SKCloudServiceSetupMessageIdentifierConnect, *const SKCloudServiceSetupMessageIdentifierJoin,
    *const SKCloudServiceSetupMessageIdentifierPlayMusic;
FOUNDATION_EXPORT NSNotificationName const SKStorefrontCountryCodeDidChangeNotification,
    SKStorefrontIdentifierDidChangeNotification, SKCloudServiceCapabilitiesDidChangeNotification;
FOUNDATION_EXPORT NSErrorDomain const SKANErrorDomain;
@class SKStoreProductViewController;
@protocol SKStoreProductViewControllerDelegate <NSObject>
@optional
- (void)productViewControllerDidFinish:(SKStoreProductViewController *)viewController;
@end
@interface SKStoreProductViewController : UIViewController
@property (nonatomic, weak, nullable) id<SKStoreProductViewControllerDelegate> delegate;
- (void)loadProductWithParameters:(NSDictionary<NSString *, id> *)parameters
                  completionBlock:(nullable void (^)(BOOL result, NSError *_Nullable error))block;
@end
NS_ASSUME_NONNULL_END
#endif
