#import <PassKit/PassKit.h>
#include "apx.h"

// Public constant values from a small Xcode program.
PKPaymentNetwork const PKPaymentNetworkAmex = @"AmEx";
PKPaymentNetwork const PKPaymentNetworkDiscover = @"Discover";
PKPaymentNetwork const PKPaymentNetworkMaestro = @"Maestro";
PKPaymentNetwork const PKPaymentNetworkMasterCard = @"MasterCard";
PKPaymentNetwork const PKPaymentNetworkVisa = @"Visa";
PKContactField const PKContactFieldEmailAddress = @"email";
PKContactField const PKContactFieldPostalAddress = @"post";
NSString *const PKPaymentErrorPostalAddressUserInfoKey = @"PKPaymentErrorPostalAddress";
PKPaymentNetwork const PKPaymentNetworkBancontact = @"Bancontact";
PKPaymentNetwork const PKPaymentNetworkCartesBancaires = @"CartesBancaires";
PKPaymentNetwork const PKPaymentNetworkChinaUnionPay = @"ChinaUnionPay";
PKPaymentNetwork const PKPaymentNetworkDankort = @"Dankort";
PKPaymentNetwork const PKPaymentNetworkEftpos = @"Eftpos";
PKPaymentNetwork const PKPaymentNetworkElectron = @"Electron";
PKPaymentNetwork const PKPaymentNetworkElo = @"Elo";
PKPaymentNetwork const PKPaymentNetworkGirocard = @"girocard";
PKPaymentNetwork const PKPaymentNetworkIDCredit = @"iD";
PKPaymentNetwork const PKPaymentNetworkInterac = @"Interac";
PKPaymentNetwork const PKPaymentNetworkJCB = @"JCB";
PKPaymentNetwork const PKPaymentNetworkMada = @"mada";
PKPaymentNetwork const PKPaymentNetworkMir = @"Mir";
PKPaymentNetwork const PKPaymentNetworkPagoBancomat = @"PagoBancomat";
PKPaymentNetwork const PKPaymentNetworkPrivateLabel = @"PrivateLabel";
PKPaymentNetwork const PKPaymentNetworkQuicPay = @"QUICPay";
PKPaymentNetwork const PKPaymentNetworkSuica = @"Suica";
PKPaymentNetwork const PKPaymentNetworkVPay = @"VPay";

@implementation PKPaymentSummaryItem
+ (instancetype)summaryItemWithLabel:(NSString *)label amount:(NSDecimalNumber *)amount {
  return [self summaryItemWithLabel:label amount:amount type:PKPaymentSummaryItemTypeFinal];
}
+ (instancetype)summaryItemWithLabel:(NSString *)label amount:(NSDecimalNumber *)amount type:(PKPaymentSummaryItemType)type {
  PKPaymentSummaryItem *item = [self new];
  item.label = label;
  item.amount = amount;
  item.type = type;
  return item;
}
@end

@implementation PKRecurringPaymentSummaryItem
@end

@implementation PKRecurringPaymentRequest
- (instancetype)initWithPaymentDescription:(NSString *)description regularBilling:(PKRecurringPaymentSummaryItem *)billing
                            managementURL:(NSURL *)url {
  if ((self = [super init])) {
    _paymentDescription = [description copy];
    _regularBilling = billing;
    _managementURL = [url copy];
  }
  return self;
}
@end

@implementation PKPaymentRequest
+ (NSArray *)availableNetworks { return @[]; }
- (instancetype)init {
  if ((self = [super init])) {
    _merchantIdentifier = _countryCode = _currencyCode = @"";
    _supportedNetworks = @[];
    _paymentSummaryItems = @[];
  }
  return self;
}
@end

@implementation PKPayment
@end
@implementation PKPaymentAuthorizationResult
- (instancetype)initWithStatus:(PKPaymentAuthorizationStatus)status errors:(NSArray *)errors {
  if ((self = [super init])) {
    _status = status;
    _errors = [errors copy];
  }
  return self;
}
@end

@implementation PKPaymentMerchantSession {
  NSDictionary *_session;
}
- (instancetype)initWithDictionary:(NSDictionary *)dictionary {
  if ((self = [super init])) _session = [dictionary copy];
  return self;
}
@end

@implementation PKPaymentRequestMerchantSessionUpdate
- (instancetype)initWithStatus:(PKPaymentAuthorizationStatus)status merchantSession:(PKPaymentMerchantSession *)session {
  if ((self = [super init])) {
    _status = status;
    _session = session;
  }
  return self;
}
@end

// There is no payment service. Never show a prompt or call an authorization delegate.
@implementation PKPaymentAuthorizationController
+ (BOOL)canMakePayments { return NO; }
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray *)networks { return NO; }
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray *)networks capabilities:(PKMerchantCapability)capabilities { return NO; }
- (instancetype)initWithPaymentRequest:(PKPaymentRequest *)request { return [super init]; }
- (void)presentWithCompletion:(void (^)(BOOL))completion {
  apx_gap("PassKit: payment authorization unavailable");
  if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(NO); });
}
- (void)dismissWithCompletion:(void (^)(void))completion {
  if (completion) dispatch_async(dispatch_get_main_queue(), completion);
}
@end

@implementation PKPaymentAuthorizationViewController
+ (BOOL)canMakePayments { return NO; }
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray *)networks { return NO; }
+ (BOOL)canMakePaymentsUsingNetworks:(NSArray *)networks capabilities:(PKMerchantCapability)capabilities { return NO; }
- (instancetype)initWithPaymentRequest:(PKPaymentRequest *)request {
  apx_gap("PassKit: payment authorization unavailable");
  return nil;
}
@end

@implementation PKPaymentButton
+ (instancetype)buttonWithType:(PKPaymentButtonType)type style:(PKPaymentButtonStyle)style {
  return [[self alloc] initWithPaymentButtonType:type paymentButtonStyle:style];
}
- (instancetype)initWithPaymentButtonType:(PKPaymentButtonType)type paymentButtonStyle:(PKPaymentButtonStyle)style {
  apx_gap("PassKit: payment button unavailable");
  if ((self = [super initWithFrame:CGRectZero])) self.enabled = NO;
  return self;
}
@end
