#import <Contacts/Contacts.h>
#import <ContactsUI/ContactsUI.h>
#import "ApxSystem_Private.h"

NSString *const CNErrorDomain = @"CNErrorDomain";
NSString *const CNContactStoreDidChangeNotification = @"CNContactStoreDidChangeNotification";
// Every key is the property's name.
#define KEYS(K) \
  K(Identifier, identifier) \
  K(PhoneticGivenName, phoneticGivenName) K(PhoneticMiddleName, phoneticMiddleName) \
  K(PhoneticFamilyName, phoneticFamilyName) K(PreviousFamilyName, previousFamilyName) \
  K(PhoneticOrganizationName, phoneticOrganizationName) K(NonGregorianBirthday, nonGregorianBirthday) \
  K(Relations, contactRelations) K(SocialProfiles, socialProfiles) \
  K(InstantMessageAddresses, instantMessageAddresses) K(Dates, dates) \
  K(NamePrefix, namePrefix) K(GivenName, givenName) K(MiddleName, middleName) K(FamilyName, familyName) \
      K(NameSuffix, nameSuffix) K(Nickname, nickname) K(OrganizationName, organizationName) \
          K(DepartmentName, departmentName) K(JobTitle, jobTitle) K(Birthday, birthday) K(Note, note) \
              K(ImageData, imageData) K(ThumbnailImageData, thumbnailImageData) \
                  K(ImageDataAvailable, imageDataAvailable) K(Type, contactType) K(PhoneNumbers, phoneNumbers) \
                      K(EmailAddresses, emailAddresses) K(PostalAddresses, postalAddresses) \
                          K(UrlAddresses, urlAddresses)
#define K(name, property) NSString *const CNContact##name##Key = @#property;
KEYS(K)
#undef K
NSString *const CNLabelHome = @"_$!<Home>!$_", *const CNLabelWork = @"_$!<Work>!$_",
                *const CNLabelOther = @"_$!<Other>!$_", *const CNLabelPhoneNumberiPhone = @"iPhone",
                *const CNLabelPhoneNumberMobile = @"_$!<Mobile>!$_", *const CNLabelPhoneNumberMain = @"_$!<Main>!$_";
NSString *const CNLabelSchool = @"_$!<School>!$_", *const CNLabelURLAddressHomePage = @"_$!<HomePage>!$_",
                *const CNLabelDateAnniversary = @"_$!<Anniversary>!$_",
                *const CNLabelPhoneNumberHomeFax = @"_$!<HomeFAX>!$_",
                *const CNLabelPhoneNumberWorkFax = @"_$!<WorkFAX>!$_",
                *const CNLabelPhoneNumberOtherFax = @"_$!<OtherFAX>!$_",
                *const CNLabelPhoneNumberPager = @"_$!<Pager>!$_", *const CNLabelEmailiCloud = @"iCloud",
                *const CNLabelPhoneNumberAppleWatch = @"APPLEWATCH";
NSString *const CNLabelContactRelationFather = @"_$!<Father>!$_",
                *const CNLabelContactRelationMother = @"_$!<Mother>!$_",
                *const CNLabelContactRelationParent = @"_$!<Parent>!$_",
                *const CNLabelContactRelationBrother = @"_$!<Brother>!$_",
                *const CNLabelContactRelationSister = @"_$!<Sister>!$_",
                *const CNLabelContactRelationSibling = @"_$!<Sibling>!$_",
                *const CNLabelContactRelationSon = @"_$!<Son>!$_",
                *const CNLabelContactRelationDaughter = @"_$!<Daughter>!$_",
                *const CNLabelContactRelationChild = @"_$!<Child>!$_",
                *const CNLabelContactRelationFriend = @"_$!<Friend>!$_",
                *const CNLabelContactRelationSpouse = @"_$!<Spouse>!$_",
                *const CNLabelContactRelationPartner = @"_$!<Partner>!$_",
                *const CNLabelContactRelationAssistant = @"_$!<Assistant>!$_",
                *const CNLabelContactRelationManager = @"_$!<Manager>!$_",
                *const CNLabelContactRelationColleague = @"_$!<Colleague>!$_",
                *const CNLabelContactRelationTeacher = @"_$!<Teacher>!$_",
                *const CNLabelContactRelationWife = @"_$!<Wife>!$_",
                *const CNLabelContactRelationHusband = @"_$!<Husband>!$_",
                *const CNLabelContactRelationGrandparent = @"_$!<Grandparent>!$_",
                *const CNLabelContactRelationGrandchild = @"_$!<Grandchild>!$_";
NSString *const CNPostalAddressStreetKey = @"street", *const CNPostalAddressSubLocalityKey = @"subLocality",
                *const CNPostalAddressCityKey = @"city",
                *const CNPostalAddressSubAdministrativeAreaKey = @"subAdministrativeArea",
                *const CNPostalAddressStateKey = @"state", *const CNPostalAddressPostalCodeKey = @"postalCode",
                *const CNPostalAddressCountryKey = @"country",
                *const CNPostalAddressISOCountryCodeKey = @"ISOCountryCode";
NSString *const CNSocialProfileURLStringKey = @"urlString", *const CNSocialProfileUsernameKey = @"username",
                *const CNSocialProfileUserIdentifierKey = @"userIdentifier",
                *const CNSocialProfileServiceKey = @"service", *const CNSocialProfileServiceFacebook = @"Facebook",
                *const CNSocialProfileServiceFlickr = @"Flickr", *const CNSocialProfileServiceLinkedIn = @"LinkedIn",
                *const CNSocialProfileServiceMySpace = @"MySpace",
                *const CNSocialProfileServiceSinaWeibo = @"SinaWeibo",
                *const CNSocialProfileServiceTencentWeibo = @"TencentWeibo",
                *const CNSocialProfileServiceTwitter = @"Twitter", *const CNSocialProfileServiceYelp = @"Yelp",
                *const CNSocialProfileServiceGameCenter = @"GameCenter";
NSString *const CNInstantMessageAddressUsernameKey = @"username", *const CNInstantMessageAddressServiceKey = @"service",
                *const CNInstantMessageServiceAIM = @"AIM", *const CNInstantMessageServiceFacebook = @"Facebook",
                *const CNInstantMessageServiceGaduGadu = @"GaduGadu",
                *const CNInstantMessageServiceGoogleTalk = @"GoogleTalk", *const CNInstantMessageServiceICQ = @"ICQ",
                *const CNInstantMessageServiceJabber = @"Jabber", *const CNInstantMessageServiceMSN = @"MSN",
                *const CNInstantMessageServiceQQ = @"QQ", *const CNInstantMessageServiceSkype = @"Skype",
                *const CNInstantMessageServiceYahoo = @"Yahoo";
NSString *const CNContactRelationNameKey = @"name",
                *const CNContactPropertyNotFetchedExceptionName = @"CNContactPropertyNotFetchedExceptionName",
                *const CNContactPropertyAttribute = @"CNContactProperty";
NSString *const CNErrorUserInfoAffectedRecordsKey = @"CNErrorUserInfoAffectedRecordsKey",
                *const CNErrorUserInfoAffectedRecordIdentifiersKey = @"CNErrorUserInfoAffectedRecordIdentifiersKey",
                *const CNErrorUserInfoValidationErrorsKey = @"CNErrorUserInfoValidationErrorsKey",
                *const CNErrorUserInfoKeyPathsKey = @"CNErrorUserInfoKeyPathsKey";
NSString *const CNContainerIdentifierKey = @"identifier", *const CNContainerNameKey = @"name",
                *const CNContainerTypeKey = @"type", *const CNGroupIdentifierKey = @"identifier",
                *const CNGroupNameKey = @"name", *const CNPostalAddressPropertyAttribute = @"CNPostalAddressProperty",
                *const CNPostalAddressLocalizedPropertyNameAttribute = @"CNPostalAddressLocalizedPropertyName";

@implementation CNLabeledValue
+ (instancetype)labeledValueWithLabel:(NSString *)label value:(id)value {
  return [[self alloc] initWithLabel:label value:value];
}
- (instancetype)initWithLabel:(NSString *)label value:(id)value {
  if ((self = [super init])) {
    _identifier = [NSUUID UUID].UUIDString;
    _label = [label copy];
    _value = [value copy];
  }
  return self;
}
+ (NSString *)localizedStringForLabel:(NSString *)label {
  if ([label hasPrefix:@"_$!<"] && [label hasSuffix:@">!$_"])
    return [label substringWithRange:NSMakeRange(4, label.length - 8)].lowercaseString;
  return label;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)o {
  if (o == self) return YES;
  if (![o isKindOfClass:[CNLabeledValue class]]) return NO;
  CNLabeledValue *v = o;
  return [v.identifier isEqual:_identifier] && (v.label == _label || [v.label isEqual:_label]) &&
         (v.value == _value || [v.value isEqual:_value]);
}
- (NSUInteger)hash { return _identifier.hash; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c {
  [c encodeObject:_identifier forKey:@"identifier"];
  [c encodeObject:_label forKey:@"label"];
  [c encodeObject:_value forKey:@"value"];
}
- (instancetype)initWithCoder:(NSCoder *)c {
  NSSet *kinds = [NSSet setWithObjects:[NSString class], [NSDateComponents class], [CNPhoneNumber class],
                                       [CNPostalAddress class], nil];
  NSString *label = [c decodeObjectOfClass:[NSString class] forKey:@"label"];
  if ((self = [self initWithLabel:label value:[c decodeObjectOfClasses:kinds forKey:@"value"]]))
    _identifier = [c decodeObjectOfClass:[NSString class] forKey:@"identifier"] ?: _identifier;
  return self;
}
@end
@implementation CNPhoneNumber
+ (instancetype)phoneNumberWithStringValue:(NSString *)s { return [[self alloc] initWithStringValue:s]; }
- (instancetype)initWithStringValue:(NSString *)s {
  if (!s) return nil;
  if ((self = [super init])) _stringValue = [s copy];
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[CNPhoneNumber class]] && [[o stringValue] isEqual:_stringValue]; }
- (NSUInteger)hash { return _stringValue.hash; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:_stringValue forKey:@"string"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
  return [self initWithStringValue:[c decodeObjectOfClass:[NSString class] forKey:@"string"]];
}
@end

@implementation CNPostalAddress
- (instancetype)init {
  if ((self = [super init])) _street = _city = _state = _postalCode = _country = _ISOCountryCode = @"";
  return self;
}
- (id)_apxAs:(Class)type {
  CNPostalAddress *a = [type new];
  a->_street = _street;
  a->_city = _city;
  a->_state = _state;
  a->_postalCode = _postalCode;
  a->_country = _country;
  a->_ISOCountryCode = _ISOCountryCode;
  return a;
}
- (id)copyWithZone:(NSZone *)zone { return [self _apxAs:[CNPostalAddress class]]; }
- (id)mutableCopyWithZone:(NSZone *)zone { return [self _apxAs:[CNMutablePostalAddress class]]; }
- (NSArray<NSString *> *)_apxFields {
  return @[ _street ?: @"", _city ?: @"", _state ?: @"", _postalCode ?: @"", _country ?: @"", _ISOCountryCode ?: @"" ];
}
- (BOOL)isEqual:(id)o {
  return o == self || ([o isKindOfClass:[CNPostalAddress class]] && [[o _apxFields] isEqual:[self _apxFields]]);
}
- (NSUInteger)hash { return _street.hash ^ _city.hash ^ _postalCode.hash; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:[self _apxFields] forKey:@"fields"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
  NSSet *kinds = [NSSet setWithObjects:[NSArray class], [NSString class], nil];
  NSArray *f = [c decodeObjectOfClasses:kinds forKey:@"fields"];
  if ((self = [self init]) && f.count == 6)
    _street = f[0], _city = f[1], _state = f[2], _postalCode = f[3], _country = f[4], _ISOCountryCode = f[5];
  return self;
}
@end
@implementation CNMutablePostalAddress
@dynamic street, city, state, postalCode, country, ISOCountryCode;
- (void)setStreet:(NSString *)s { _street = [s copy]; }
- (void)setCity:(NSString *)s { _city = [s copy]; }
- (void)setState:(NSString *)s { _state = [s copy]; }
- (void)setPostalCode:(NSString *)s { _postalCode = [s copy]; }
- (void)setCountry:(NSString *)s { _country = [s copy]; }
- (void)setISOCountryCode:(NSString *)s { _ISOCountryCode = [s copy]; }
@end

@implementation CNContact
- (instancetype)init {
  if ((self = [super init])) {
    _values = [NSMutableDictionary dictionary];
    _values[@"identifier"] = [NSUUID UUID].UUIDString;
  }
  return self;
}
- (id)_apxAs:(Class)type {
  CNContact *c = [type new];
  c->_values = [_values mutableCopy];
  return c;
}
- (id)copyWithZone:(NSZone *)zone { return [self _apxAs:[CNContact class]]; }
- (id)mutableCopyWithZone:(NSZone *)zone { return [self _apxAs:[CNMutableContact class]]; }
- (BOOL)isEqual:(id)o {
  return o == self || ([o isKindOfClass:[CNContact class]] && [((CNContact *)o)->_values isEqual:_values]);
}
- (NSUInteger)hash { return self.identifier.hash; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:_values forKey:@"values"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
  NSSet *kinds = [NSSet setWithObjects:[NSDictionary class], [NSArray class], [NSString class], [NSNumber class],
                                       [NSData class], [NSDateComponents class], [CNLabeledValue class], nil];
  NSDictionary *values = [c decodeObjectOfClasses:kinds forKey:@"values"];
  if ((self = [self init]) && values) _values = [values mutableCopy];
  return self;
}
- (NSString *)identifier { return _values[@"identifier"]; }
- (CNContactType)contactType { return [_values[@"contactType"] integerValue]; }
#define TEXT(name) - (NSString *)name { return _values[@#name] ?: @""; }
TEXT(namePrefix)
    TEXT(givenName) TEXT(middleName) TEXT(familyName) TEXT(nameSuffix) TEXT(nickname) TEXT(organizationName)
        TEXT(departmentName) TEXT(jobTitle) TEXT(note) TEXT(phoneticGivenName) TEXT(phoneticMiddleName)
            TEXT(phoneticFamilyName) TEXT(previousFamilyName) TEXT(phoneticOrganizationName)
#define LIST(name) - (NSArray *)name { return _values[@#name] ?: @[]; }
            LIST(phoneNumbers) LIST(emailAddresses) LIST(postalAddresses) LIST(urlAddresses) LIST(contactRelations)
                LIST(socialProfiles) LIST(instantMessageAddresses) LIST(dates) -
    (NSData *)imageData { return _values[@"imageData"]; }
- (NSData *)thumbnailImageData { return _values[@"imageData"]; }
- (BOOL)imageDataAvailable { return _values[@"imageData"] != nil; }
- (NSDateComponents *)birthday { return _values[@"birthday"]; }
- (NSDateComponents *)nonGregorianBirthday { return _values[@"nonGregorianBirthday"]; }
- (BOOL)isKeyAvailable:(NSString *)key { return YES; }
- (BOOL)areKeysAvailable:(NSArray *)keys { return YES; }
+ (NSPredicate *)predicateForContactsMatchingName:(NSString *)name { return [NSPredicate predicateWithValue:NO]; }
+ (NSPredicate *)predicateForContactsWithIdentifiers:(NSArray *)identifiers {
  return [NSPredicate predicateWithValue:NO];
}
@end
@implementation CNMutableContact
@dynamic contactType, namePrefix, givenName, middleName, familyName, nameSuffix, nickname, organizationName,
    departmentName, jobTitle, note, imageData, phoneNumbers, emailAddresses, postalAddresses, urlAddresses, birthday,
    phoneticGivenName, phoneticMiddleName, phoneticFamilyName, previousFamilyName, phoneticOrganizationName,
    contactRelations, socialProfiles, instantMessageAddresses, dates, nonGregorianBirthday;
- (void)setContactType:(CNContactType)type { _values[@"contactType"] = @(type); }
#define SET(Setter, type, key) - (void)set##Setter:(type)v { _values[@#key] = [v copy]; }
SET(NamePrefix, NSString *, namePrefix)
SET(GivenName, NSString *, givenName) SET(MiddleName, NSString *, middleName) SET(FamilyName, NSString *, familyName)
    SET(NameSuffix, NSString *, nameSuffix) SET(Nickname, NSString *, nickname)
        SET(OrganizationName, NSString *, organizationName) SET(DepartmentName, NSString *, departmentName)
            SET(JobTitle, NSString *, jobTitle) SET(Note, NSString *, note) SET(ImageData, NSData *, imageData)
                SET(PhoneNumbers, NSArray *, phoneNumbers) SET(EmailAddresses, NSArray *, emailAddresses)
                    SET(PostalAddresses, NSArray *, postalAddresses) SET(UrlAddresses, NSArray *, urlAddresses)
                        SET(Birthday, NSDateComponents *, birthday)
SET(PhoneticGivenName, NSString *, phoneticGivenName)
SET(PhoneticMiddleName, NSString *, phoneticMiddleName) SET(PhoneticFamilyName, NSString *, phoneticFamilyName)
SET(PreviousFamilyName, NSString *, previousFamilyName) SET(ContactRelations, NSArray *, contactRelations)
SET(PhoneticOrganizationName, NSString *, phoneticOrganizationName) SET(SocialProfiles, NSArray *, socialProfiles)
SET(InstantMessageAddresses, NSArray *, instantMessageAddresses) SET(Dates, NSArray *, dates)
SET(NonGregorianBirthday, NSDateComponents *, nonGregorianBirthday)
@end

@implementation CNContactFormatter
+ (id<CNKeyDescriptor>)descriptorForRequiredKeysForStyle:(CNContactFormatterStyle)style { return @"apx.name"; }
+ (NSString *)stringFromContact:(CNContact *)c style:(CNContactFormatterStyle)style {
  if (c.contactType == CNContactTypeOrganization && c.organizationName.length) return c.organizationName;
  NSMutableArray *parts = [NSMutableArray array];
  for (NSString *s in @[ c.namePrefix, c.givenName, c.middleName, c.familyName, c.nameSuffix ])
    if (s.length) [parts addObject:s];
  return parts.count ? [parts componentsJoinedByString:@" "] : c.organizationName.length ? c.organizationName : nil;
}
- (NSString *)stringFromContact:(CNContact *)contact {
  return [CNContactFormatter stringFromContact:contact style:_style];
}
- (NSString *)stringForObjectValue:(id)o {
  return [o isKindOfClass:[CNContact class]] ? [self stringFromContact:o] : nil;
}
@end
@implementation CNContactFetchRequest
- (instancetype)initWithKeysToFetch:(NSArray *)keys {
  if ((self = [super init])) {
    _keysToFetch = [keys copy];
    _unifyResults = YES;
  }
  return self;
}
@end
@implementation CNSaveRequest
- (void)addContact:(CNMutableContact *)contact toContainerWithIdentifier:(NSString *)identifier {}
- (void)updateContact:(CNMutableContact *)contact {}
- (void)deleteContact:(CNMutableContact *)contact {}
@end

static BOOL refuse(NSError **error, CNErrorCode code, NSString *why) {
  if (error) *error = [NSError errorWithDomain:CNErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : why}];
  return NO;
}
@implementation CNContactStore
+ (CNAuthorizationStatus)authorizationStatusForEntityType:(CNEntityType)type {
  NSInteger a = ApxPermission(@"contacts");
  return !a      ? CNAuthorizationStatusNotDetermined
         : a > 0 ? CNAuthorizationStatusAuthorized
                 : CNAuthorizationStatusDenied;
}
- (void)requestAccessForEntityType:(CNEntityType)type completionHandler:(void (^)(BOOL, NSError *))handler {
  ApxPermissionAskSimple(@"contacts", @"NSContactsUsageDescription", @"Access Your Contacts", ^(NSInteger a) {
    NSError *error = nil;
    if (a <= 0) refuse(&error, CNErrorCodeAuthorizationDenied, @"Access Denied");
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ if (handler) handler(a > 0, error); });
  });
}
- (BOOL)_apxAllowed:(NSError **)error {
  if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] == CNAuthorizationStatusAuthorized)
    return YES;
  return refuse(error, CNErrorCodeAuthorizationDenied, @"Access Denied");
}
- (NSArray *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate
                                  keysToFetch:(NSArray *)keys
                                        error:(NSError **)error {
  return [self _apxAllowed:error] ? @[] : nil;
}
- (CNContact *)unifiedContactWithIdentifier:(NSString *)identifier keysToFetch:(NSArray *)keys error:(NSError **)error {
  if ([self _apxAllowed:error]) refuse(error, CNErrorCodeRecordDoesNotExist, @"Updated Record Does Not Exist");
  return nil;
}
- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)request
                                    error:(NSError **)error
                               usingBlock:(void (^)(CNContact *, BOOL *))block {
  return [self _apxAllowed:error];
}
- (BOOL)executeSaveRequest:(CNSaveRequest *)request error:(NSError **)error {
  if (![self _apxAllowed:error]) return NO;
  apx_gap("Contacts: saving (it fails)");
  return refuse(error, CNErrorCodeDataAccessError, @"Contacts cannot be saved here.");
}
- (NSString *)defaultContainerIdentifier { return @""; }
@end

@implementation CNContactProperty
@end
@implementation CNContactPickerViewController
- (void)viewDidLoad {
  [super viewDidLoad];
  apx_gap("CNContactPickerViewController (its address book is empty: Cancel is all there is)");
  __weak CNContactPickerViewController *weak = self;
  ApxPlaceholder(self, @"Contacts", @"Cancel", nil, @"No Contacts", ^{
    id<CNContactPickerDelegate> d = weak.delegate;
    ApxDismiss(weak);
    if ([d respondsToSelector:@selector(contactPickerDidCancel:)]) [d contactPickerDidCancel:weak];
  });
}
@end
