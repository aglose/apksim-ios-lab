#import "Check.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import <FileProvider/FileProvider.h>
#import <HomeKit/HomeKit.h>
#import <PassKit/PassKit.h>

// ---- File provider domains ----
static NSArray<NSFileProviderDomain *> *domains(void) {
  __block NSArray *found;
  [NSFileProviderManager getDomainsWithCompletionHandler:^(NSArray *all, NSError *e) { found = all; }];
  waits(^{ return (BOOL)(found != nil); });
  return found;
}
static NSError *after(void (^call)(void (^done)(NSError *))) {
  __block BOOL over = NO;
  __block NSError *error;
  call(^(NSError *e) { error = e, over = YES; });
  if (!waits(^{ return over; })) error = [NSError errorWithDomain:@"no answer" code:0 userInfo:nil];
  return error;
}
void checkFiles(void) {
  NSFileProviderDomain *work = [[NSFileProviderDomain alloc] initWithIdentifier:@"work/1" displayName:@"Work"];
  NSFileProviderDomain *home = [[NSFileProviderDomain alloc] initWithIdentifier:@"home" displayName:@"Home" pathRelativeToDocumentStorage:@"home"];
  CHECK(work.replicated && !home.replicated && work.userEnabled);
  work.userInfo = @{@"a" : @1};
  SAME(after(^(void (^done)(NSError *)) { [NSFileProviderManager addDomain:work completionHandler:done]; }), nil);
  SAME(after(^(void (^done)(NSError *)) { [NSFileProviderManager addDomain:home completionHandler:done]; }), nil);
  SAME([domains() valueForKey:@"identifier"], (@[ @"home", @"work/1" ]));
  SAME(domains().lastObject.userInfo, @{@"a" : @1});
  NSFileProviderManager *m = [NSFileProviderManager managerForDomain:work];
  SAME(after(^(void (^done)(NSError *)) { [m disconnectWithReason:@"signed out" options:0 completionHandler:done]; }), nil);
  CHECK(domains().lastObject.disconnected && work.disconnected);
  SAME(after(^(void (^done)(NSError *)) { [m signalEnumeratorForContainerItemIdentifier:NSFileProviderRootContainerItemIdentifier completionHandler:done]; }), nil);
  NSError *none = after(^(void (^done)(NSError *)) { [m evictItemWithIdentifier:@"x" completionHandler:done]; });
  CHECK([none.domain isEqual:NSFileProviderErrorDomain] && none.code == NSFileProviderErrorNoSuchItem);
  NSURL *temporary = [m temporaryDirectoryURLWithError:NULL];
  CHECK([temporary checkResourceIsReachableAndReturnError:NULL] && [temporary.path hasPrefix:m.documentStorageURL.path]);
  SAME(after(^(void (^done)(NSError *)) { [NSFileProviderManager removeDomain:work completionHandler:done]; }), nil);
  CHECK(after(^(void (^done)(NSError *)) { [NSFileProviderManager removeDomain:work completionHandler:done]; }).code == NSFileProviderErrorProviderDomainNotFound);
  SAME(after(^(void (^done)(NSError *)) { [NSFileProviderManager removeAllDomainsWithCompletionHandler:done]; }), nil);
  CHECK(domains().count == 0);
  NSString *no = nil;
  SAME([[NSFileProviderDomain alloc] initWithIdentifier:@"bare" displayName:no].displayName, @"");
  CHECK(after(^(void (^done)(NSError *)) { [NSFileProviderManager addDomain:[[NSFileProviderDomain alloc] initWithIdentifier:no displayName:@"x"] completionHandler:done]; }) != nil);
  CHECK(NSFileProviderInitialPageSortedByName.length && ![NSFileProviderInitialPageSortedByName isEqual:NSFileProviderInitialPageSortedByDate]);
  CHECK([[NSFileProviderExtension new] URLForItemWithPersistentIdentifier:@"x"] == nil);
}

// ---- Home ----
void checkHome(void) {
  NSDateComponents *seven = [NSDateComponents new];
  seven.hour = 7;
  HMCalendarEvent *at = [[HMCalendarEvent alloc] initWithFireDateComponents:seven];
  HMMutableCalendarEvent *eight = [at mutableCopy];
  eight.fireDateComponents = ({ NSDateComponents *c = [NSDateComponents new]; c.hour = 8; c; });
  CHECK(at.fireDateComponents.hour == 7 && eight.fireDateComponents.hour == 8);
  HMSignificantTimeEvent *sunset = [[HMSignificantTimeEvent alloc] initWithSignificantEvent:HMSignificantEventSunset offset:nil];
  HMMutablePresenceEvent *leaving = [[HMMutablePresenceEvent alloc] initWithPresenceEventType:HMPresenceEventTypeLastExit presenceUserType:HMPresenceEventUserTypeHomeUsers];
  leaving.presenceEventType = HMPresenceEventTypeFirstEntry;
  CHECK(leaving.presenceEventType == HMPresenceEventTypeAtHome);
  NSPredicate *dark = [HMEventTrigger predicateForEvaluatingTriggerOccurringAfterSignificantEvent:sunset];
  NSPredicate *both = [NSCompoundPredicate andPredicateWithSubpredicates:@[ dark, [HMEventTrigger predicateForEvaluatingTriggerOccurringBeforeDateWithComponents:seven] ]];
  HMEventTrigger *trigger = [[HMEventTrigger alloc] initWithName:@"Evening" events:@[ sunset, leaving ] predicate:both];
  SAME(trigger.name, @"Evening");
  CHECK(trigger.events.count == 2 && trigger.endEvents.count == 0 && trigger.triggerActivationState == HMEventTriggerActivationStateDisabled);
  CHECK(after(^(void (^done)(NSError *)) { [trigger addEvent:at completionHandler:done]; }).code == HMErrorCodeObjectNotAssociatedToAnyHome);
  HMNumberRange *warm = [HMNumberRange numberRangeWithMinValue:@25];
  CHECK([warm.minValue isEqual:@25] && !warm.maxValue);
  SAME([[HMAccessorySetupPayload alloc] initWithURL:[NSURL URLWithString:@"https://example.com"]], nil);
  SAME([[HMAccessorySetupPayload alloc] initWithURL:[NSURL URLWithString:@"0023ISYWY1234"]], nil);
  HMAccessorySetupRequest *request = [HMAccessorySetupRequest new];
  request.payload = [[HMAccessorySetupPayload alloc] initWithURL:[NSURL URLWithString:@"X-HM://0023ISYWY1234"]];
  CHECK(request.payload != nil);
  CHECK(after(^(void (^done)(NSError *)) {
    [[HMAccessorySetupManager new] performAccessorySetupUsingRequest:request completionHandler:^(HMAccessorySetupResult *r, NSError *e) { done(e); }];
  }).code == HMErrorCodeNotSignedIntoiCloud);
  CHECK([HMCameraView new].cameraSource == nil);
}

// ---- Wallet ----
@interface CardListener : NSObject <PKAddPaymentPassViewControllerDelegate>
@property NSError *error;
@end
@implementation CardListener
- (void)addPaymentPassViewController:(PKAddPaymentPassViewController *)c generateRequestWithCertificateChain:(NSArray<NSData *> *)chain nonce:(NSData *)n
                      nonceSignature:(NSData *)s completionHandler:(void (^)(PKAddPaymentPassRequest *))handler {}
- (void)addPaymentPassViewController:(PKAddPaymentPassViewController *)c didFinishAddingPaymentPass:(PKPaymentPass *)p error:(NSError *)e {
  self.error = e;
  [c.presentingViewController dismissViewControllerAnimated:NO completion:nil];
}
@end
void checkWallet(void) {
  CHECK(![PKAddPaymentPassViewController canAddPaymentPass]);
  SAME([[PKAddPaymentPassRequestConfiguration alloc] initWithEncryptionScheme:@"rot13"], nil);
  PKAddPaymentPassRequestConfiguration *about = [[PKAddPaymentPassRequestConfiguration alloc] initWithEncryptionScheme:PKEncryptionSchemeECC_V2];
  about.cardholderName = @"A Person";
  CardListener *l = [CardListener new];
  UIViewController *root = UIApplication.sharedApplication.delegate.window.rootViewController;
  [root presentViewController:[[PKAddPaymentPassViewController alloc] initWithRequestConfiguration:about delegate:l] animated:NO completion:nil];
  PLEASE(@"tap-text Cancel");
  CHECK(waits(^{ return (BOOL)(l.error != nil); }));
  CHECK(l.error.code == PKAddPaymentPassErrorUnsupported);
  CHECK(waits(^{ return (BOOL)(root.presentedViewController == nil); }));

  PKIdentityDriversLicenseDescriptor *license = [PKIdentityDriversLicenseDescriptor new];
  [license addElements:@[ PKIdentityElement.givenNameElement, [PKIdentityElement ageThresholdElementWithAge:21] ] withIntentToStore:PKIdentityIntentToStore.willNotStoreIntent];
  [license addElements:@[ PKIdentityElement.givenNameElement ] withIntentToStore:[PKIdentityIntentToStore mayStoreIntentForDays:3]];
  CHECK(license.elements.count == 2);
  SAME([license intentToStoreForElement:PKIdentityElement.givenNameElement], [PKIdentityIntentToStore mayStoreIntentForDays:3]);
  SAME([license intentToStoreForElement:[PKIdentityElement ageThresholdElementWithAge:21]], PKIdentityIntentToStore.willNotStoreIntent);
  SAME([license intentToStoreForElement:PKIdentityElement.sexElement], nil);
  PKIdentityAuthorizationController *c = [PKIdentityAuthorizationController new];
  __block int can = -1;
  [c checkCanRequestDocument:license completion:^(BOOL yes) { can = yes; }];
  CHECK(waits(^{ return (BOOL)(can == 0); }));
  PKIdentityRequest *request = [PKIdentityRequest new];
  request.descriptor = license;
  CHECK(after(^(void (^done)(NSError *)) { [c requestDocument:request completion:^(PKIdentityDocument *d, NSError *e) { done(e); }]; }).code == PKIdentityErrorNotSupported);
  SAME([PKIdentityButton buttonWithLabel:PKIdentityButtonLabelVerifyAge style:PKIdentityButtonStyleBlack].accessibilityLabel, @"Verify Age with Apple Wallet");
  NSError *wrong = [PKDisbursementRequest disbursementContactInvalidErrorWithContactField:PKContactFieldName localizedDescription:@"Who?"];
  CHECK(wrong.code == PKDisbursementRecipientContactInvalidError && [wrong.localizedDescription isEqual:@"Who?"]);
}

// ---- Sign-in ----
@interface Vault : ASCredentialProviderViewController
@property ASPasswordCredentialIdentity *asked;
@end
@implementation Vault
- (void)provideCredentialWithoutUserInteractionForIdentity:(ASPasswordCredentialIdentity *)identity { self.asked = identity; }
@end
void checkSignIn(void) {
  ASCredentialServiceIdentifier *site = [[ASCredentialServiceIdentifier alloc] initWithIdentifier:@"example.com" type:ASCredentialServiceIdentifierTypeDomain];
  ASPasswordCredentialIdentity *me = [ASPasswordCredentialIdentity identityWithServiceIdentifier:site user:@"me" recordIdentifier:@"1"];
  ASPasswordCredentialRequest *request = [[ASPasswordCredentialRequest alloc] initWithCredentialIdentity:me];
  CHECK(request.type == ASCredentialRequestTypePassword);
  Vault *vault = [Vault new];
  [vault provideCredentialWithoutUserInteractionForRequest:request];
  SAME(vault.asked, me);
  NSData *data = [@"abc" dataUsingEncoding:NSUTF8StringEncoding];
  ASPasskeyCredentialIdentity *key = [ASPasskeyCredentialIdentity identityWithRelyingPartyIdentifier:@"example.com" userName:@"me" credentialID:data userHandle:data recordIdentifier:nil];
  ASPasskeyCredentialRequest *assertion = [ASPasskeyCredentialRequest requestWithCredentialIdentity:key clientDataHash:data
      userVerificationPreference:ASAuthorizationPublicKeyCredentialUserVerificationPreferenceRequired supportedAlgorithms:@[ @(ASCOSEAlgorithmIdentifierES256) ]];
  CHECK(assertion.type == ASCredentialRequestTypePasskeyAssertion);
  NSData *coded = [NSKeyedArchiver archivedDataWithRootObject:assertion requiringSecureCoding:YES error:NULL];
  ASPasskeyCredentialRequest *back = [NSKeyedUnarchiver unarchivedObjectOfClass:[ASPasskeyCredentialRequest class] fromData:coded error:NULL];
  SAME(back.clientDataHash, data);
  SAME(back.supportedAlgorithms, assertion.supportedAlgorithms);
  __block BOOL expired = NO;
  [vault.extensionContext completeRequestWithSelectedCredential:[ASPasswordCredential credentialWithUser:@"me" password:@"x"] completionHandler:^(BOOL e) { expired = e; }];
  CHECK(waits(^{ return expired; }));
  ASAuthorizationSingleSignOnProvider *company = [ASAuthorizationSingleSignOnProvider authorizationProviderWithIdentityProviderURL:[NSURL URLWithString:@"https://example.com"]];
  CHECK(!company.canPerformAuthorization && company.createRequest.userInterfaceEnabled);
  ASAuthorizationWebBrowserPublicKeyCredentialManager *keys = [ASAuthorizationWebBrowserPublicKeyCredentialManager new];
  __block NSInteger state = -1;
  [keys requestAuthorizationForPublicKeyCredentials:^(ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationState s) { state = s; }];
  CHECK(waits(^{ return (BOOL)(state == ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateAuthorized); }));
  CHECK(!ASWebAuthenticationSessionWebBrowserSessionManager.sharedManager.wasLaunchedByAuthenticationServices);
}
