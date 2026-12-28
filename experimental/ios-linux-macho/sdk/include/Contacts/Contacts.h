#ifndef APX_CONTACTS_H
#define APX_CONTACTS_H
#import <Foundation/Foundation.h>
// The permission is asked for as on a phone. The address book is the app's own: it has the contacts that the app saved.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CNErrorDomain;
typedef NS_ENUM(NSInteger, CNErrorCode) {
  CNErrorCodeCommunicationError = 1,
  CNErrorCodeDataAccessError = 2,
  CNErrorCodeAuthorizationDenied = 100,
  CNErrorCodeRecordDoesNotExist = 200,
  CNErrorCodeInsertedRecordAlreadyExists = 201,
  CNErrorCodeContainmentCycle = 202,  // UNDOCUMENTED: this number
  CNErrorCodePolicyViolation = 500,
};
typedef NS_ENUM(NSInteger, CNEntityType) { CNEntityTypeContacts };
typedef NS_ENUM(NSInteger, CNAuthorizationStatus) {
  CNAuthorizationStatusNotDetermined = 0,
  CNAuthorizationStatusRestricted,
  CNAuthorizationStatusDenied,
  CNAuthorizationStatusAuthorized,
};
typedef NS_ENUM(NSInteger, CNContactSortOrder) {
  CNContactSortOrderNone,
  CNContactSortOrderUserDefault,
  CNContactSortOrderGivenName,
  CNContactSortOrderFamilyName,
};
typedef NS_ENUM(NSInteger, CNContactType) { CNContactTypePerson, CNContactTypeOrganization };
@protocol CNKeyDescriptor <NSObject, NSSecureCoding, NSCopying>
@end
@interface NSString (Contacts) <CNKeyDescriptor>
@end
FOUNDATION_EXPORT NSString *const CNContactIdentifierKey,
    *const CNContactNamePrefixKey,
        *const CNContactGivenNameKey,
            *const CNContactMiddleNameKey,
                *const CNContactFamilyNameKey,
                    *const CNContactNameSuffixKey,
                        *const CNContactNicknameKey,
                            *const CNContactOrganizationNameKey,
                                *const CNContactDepartmentNameKey,
                                    *const CNContactJobTitleKey,
                                        *const CNContactBirthdayKey,
                                            *const CNContactNoteKey,
                                                *const CNContactImageDataKey,
                                                    *const CNContactThumbnailImageDataKey,
                                                        *const CNContactImageDataAvailableKey,
                                                            *const CNContactTypeKey,
                                                                *const CNContactPhoneNumbersKey,
                                                                    *const CNContactEmailAddressesKey,
                                                                        *const CNContactPostalAddressesKey,
                                                                            *const CNContactUrlAddressesKey;
FOUNDATION_EXPORT NSString *const CNLabelHome, *const CNLabelWork, *const CNLabelOther, *const CNLabelPhoneNumberiPhone,
    *const CNLabelPhoneNumberMobile, *const CNLabelPhoneNumberMain;
FOUNDATION_EXPORT NSString *const CNContactPhoneticGivenNameKey, *const CNContactPhoneticMiddleNameKey,
    *const CNContactPhoneticFamilyNameKey, *const CNContactPreviousFamilyNameKey,
    *const CNContactPhoneticOrganizationNameKey, *const CNContactRelationsKey, *const CNContactSocialProfilesKey,
    *const CNContactInstantMessageAddressesKey, *const CNContactDatesKey, *const CNContactNonGregorianBirthdayKey;
FOUNDATION_EXPORT NSString *const CNLabelSchool, *const CNLabelURLAddressHomePage, *const CNLabelDateAnniversary,
    *const CNLabelPhoneNumberHomeFax, *const CNLabelPhoneNumberWorkFax, *const CNLabelPhoneNumberOtherFax,
    *const CNLabelPhoneNumberPager, *const CNLabelEmailiCloud, *const CNLabelPhoneNumberAppleWatch;
FOUNDATION_EXPORT NSString *const CNLabelContactRelationFather, *const CNLabelContactRelationMother,
    *const CNLabelContactRelationParent, *const CNLabelContactRelationBrother, *const CNLabelContactRelationSister,
    *const CNLabelContactRelationSibling, *const CNLabelContactRelationSon, *const CNLabelContactRelationDaughter,
    *const CNLabelContactRelationChild, *const CNLabelContactRelationFriend, *const CNLabelContactRelationSpouse,
    *const CNLabelContactRelationPartner, *const CNLabelContactRelationAssistant, *const CNLabelContactRelationManager,
    *const CNLabelContactRelationColleague, *const CNLabelContactRelationTeacher, *const CNLabelContactRelationWife,
    *const CNLabelContactRelationHusband, *const CNLabelContactRelationGrandparent,
    *const CNLabelContactRelationGrandchild;
FOUNDATION_EXPORT NSString *const CNPostalAddressStreetKey, *const CNPostalAddressSubLocalityKey,
    *const CNPostalAddressCityKey, *const CNPostalAddressSubAdministrativeAreaKey, *const CNPostalAddressStateKey,
    *const CNPostalAddressPostalCodeKey, *const CNPostalAddressCountryKey, *const CNPostalAddressISOCountryCodeKey;
FOUNDATION_EXPORT NSString *const CNSocialProfileURLStringKey, *const CNSocialProfileUsernameKey,
    *const CNSocialProfileUserIdentifierKey, *const CNSocialProfileServiceKey, *const CNSocialProfileServiceFacebook,
    *const CNSocialProfileServiceFlickr, *const CNSocialProfileServiceLinkedIn, *const CNSocialProfileServiceMySpace,
    *const CNSocialProfileServiceSinaWeibo, *const CNSocialProfileServiceTencentWeibo,
    *const CNSocialProfileServiceTwitter, *const CNSocialProfileServiceYelp, *const CNSocialProfileServiceGameCenter;
FOUNDATION_EXPORT NSString *const CNInstantMessageAddressUsernameKey, *const CNInstantMessageAddressServiceKey,
    *const CNInstantMessageServiceAIM, *const CNInstantMessageServiceFacebook, *const CNInstantMessageServiceGaduGadu,
    *const CNInstantMessageServiceGoogleTalk, *const CNInstantMessageServiceICQ, *const CNInstantMessageServiceJabber,
    *const CNInstantMessageServiceMSN, *const CNInstantMessageServiceQQ, *const CNInstantMessageServiceSkype,
    *const CNInstantMessageServiceYahoo;
FOUNDATION_EXPORT NSString *const CNContactRelationNameKey, *const CNContactPropertyNotFetchedExceptionName,
    *const CNContactPropertyAttribute;
FOUNDATION_EXPORT NSString *const CNErrorUserInfoAffectedRecordsKey, *const CNErrorUserInfoAffectedRecordIdentifiersKey,
    *const CNErrorUserInfoValidationErrorsKey, *const CNErrorUserInfoKeyPathsKey;
FOUNDATION_EXPORT NSString *const CNContainerIdentifierKey, *const CNContainerNameKey, *const CNContainerTypeKey,
    *const CNGroupIdentifierKey, *const CNGroupNameKey, *const CNPostalAddressPropertyAttribute,
    *const CNPostalAddressLocalizedPropertyNameAttribute;
@interface CNLabeledValue<ValueType> : NSObject <NSCopying, NSSecureCoding>
+ (instancetype)labeledValueWithLabel:(nullable NSString *)label value:(ValueType)value;
- (instancetype)initWithLabel:(nullable NSString *)label value:(ValueType)value;
@property (copy, nonatomic, readonly) NSString *identifier;
@property (copy, nonatomic, readonly, nullable) NSString *label;
@property (copy, nonatomic, readonly) ValueType value;
+ (NSString *)localizedStringForLabel:(NSString *)label;
@end
@interface CNPhoneNumber : NSObject <NSCopying, NSSecureCoding>
+ (nullable instancetype)phoneNumberWithStringValue:(NSString *)stringValue;
- (nullable instancetype)initWithStringValue:(NSString *)string;
@property (copy, nonatomic, readonly) NSString *stringValue;
@end
@interface CNPostalAddress : NSObject <NSCopying, NSMutableCopying, NSSecureCoding> {
 @protected
  NSString *_street, *_city, *_state, *_postalCode, *_country, *_ISOCountryCode;
}
@property (copy, nonatomic, readonly) NSString *street, *city, *state, *postalCode, *country, *ISOCountryCode;
@end
@interface CNMutablePostalAddress : CNPostalAddress
@property (copy, nonatomic) NSString *street, *city, *state, *postalCode, *country, *ISOCountryCode;
@end
@interface CNSocialProfile : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithUrlString:(nullable NSString *)urlString username:(nullable NSString *)username userIdentifier:(nullable NSString *)userIdentifier service:(nullable NSString *)service;
@property (copy, nonatomic, readonly) NSString *urlString, *username, *userIdentifier, *service;
+ (NSString *)localizedStringForKey:(NSString *)key;
+ (NSString *)localizedStringForService:(NSString *)service;
@end
@interface CNInstantMessageAddress : NSObject <NSCopying, NSSecureCoding>
- (instancetype)initWithUsername:(NSString *)username service:(NSString *)service;
@property (copy, nonatomic, readonly) NSString *username, *service;
+ (NSString *)localizedStringForKey:(NSString *)key;
+ (NSString *)localizedStringForService:(NSString *)service;
@end
@interface CNContactRelation : NSObject <NSCopying, NSSecureCoding>
+ (instancetype)contactRelationWithName:(NSString *)name;
- (instancetype)initWithName:(NSString *)name;
@property (copy, nonatomic, readonly) NSString *name;
@end
@interface CNContact : NSObject <NSCopying, NSMutableCopying, NSSecureCoding> {
 @protected
  NSMutableDictionary<NSString *, id> *_values;
}
@property (copy, nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) CNContactType contactType;
@property (copy, nonatomic, readonly) NSString *namePrefix, *givenName, *middleName, *familyName, *nameSuffix,
    *nickname, *organizationName, *departmentName, *jobTitle, *note, *phoneticGivenName, *phoneticMiddleName,
    *phoneticFamilyName, *previousFamilyName, *phoneticOrganizationName;
@property (copy, nonatomic, readonly, nullable) NSData *imageData;
@property (copy, nonatomic, readonly, nullable) NSData *thumbnailImageData;
@property (nonatomic, readonly) BOOL imageDataAvailable;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNPhoneNumber *> *> *phoneNumbers;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<NSString *> *> *emailAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNPostalAddress *> *> *postalAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<NSString *> *> *urlAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNContactRelation *> *> *contactRelations;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNSocialProfile *> *> *socialProfiles;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNInstantMessageAddress *> *> *instantMessageAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<NSDateComponents *> *> *dates;
@property (copy, nonatomic, readonly, nullable) NSDateComponents *birthday, *nonGregorianBirthday;
- (BOOL)isKeyAvailable:(NSString *)key;
- (BOOL)areKeysAvailable:(NSArray<id<CNKeyDescriptor>> *)keyDescriptors;
+ (NSPredicate *)predicateForContactsMatchingName:(NSString *)name;
+ (NSPredicate *)predicateForContactsWithIdentifiers:(NSArray<NSString *> *)identifiers;
+ (NSPredicate *)predicateForContactsMatchingEmailAddress:(NSString *)emailAddress;
+ (NSPredicate *)predicateForContactsMatchingPhoneNumber:(CNPhoneNumber *)phoneNumber
    NS_SWIFT_NAME(predicateForContacts(matching:));
+ (NSPredicate *)predicateForContactsInContainerWithIdentifier:(NSString *)containerIdentifier;
+ (NSPredicate *)predicateForContactsInGroupWithIdentifier:(NSString *)groupIdentifier;
- (BOOL)isUnifiedWithContactWithIdentifier:(NSString *)contactIdentifier;
+ (NSString *)localizedStringForKey:(NSString *)key;
+ (id<CNKeyDescriptor>)descriptorForAllComparatorKeys;
+ (NSComparator)comparatorForNameSortOrder:(CNContactSortOrder)sortOrder;
@end
@interface CNMutableContact : CNContact
@property (nonatomic) CNContactType contactType;
@property (copy, nonatomic) NSString *namePrefix, *givenName, *middleName, *familyName, *nameSuffix, *nickname,
    *organizationName, *departmentName, *jobTitle, *note, *phoneticGivenName, *phoneticMiddleName, *phoneticFamilyName,
    *previousFamilyName, *phoneticOrganizationName;
@property (copy, nonatomic, nullable) NSData *imageData;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNPhoneNumber *> *> *phoneNumbers;
@property (copy, nonatomic) NSArray<CNLabeledValue<NSString *> *> *emailAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNPostalAddress *> *> *postalAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<NSString *> *> *urlAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNContactRelation *> *> *contactRelations;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNSocialProfile *> *> *socialProfiles;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNInstantMessageAddress *> *> *instantMessageAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<NSDateComponents *> *> *dates;
@property (copy, nonatomic, nullable) NSDateComponents *birthday, *nonGregorianBirthday;
@end
typedef NS_ENUM(NSInteger, CNContactFormatterStyle) {
  CNContactFormatterStyleFullName,
  CNContactFormatterStylePhoneticFullName
};
@interface CNContactFormatter : NSFormatter
+ (id<CNKeyDescriptor>)descriptorForRequiredKeysForStyle:(CNContactFormatterStyle)style;
+ (nullable NSString *)stringFromContact:(CNContact *)contact style:(CNContactFormatterStyle)style;
@property (nonatomic) CNContactFormatterStyle style;
- (nullable NSString *)stringFromContact:(CNContact *)contact;
@end
@interface CNContactFetchRequest : NSObject
- (instancetype)initWithKeysToFetch:(NSArray<id<CNKeyDescriptor>> *)keysToFetch;
@property (copy, nonatomic, nullable) NSPredicate *predicate;
@property (copy, nonatomic) NSArray<id<CNKeyDescriptor>> *keysToFetch;
@property (nonatomic) BOOL unifyResults;
@property (nonatomic) BOOL mutableObjects;
@property (nonatomic) CNContactSortOrder sortOrder;
@end
typedef NS_ENUM(NSInteger, CNContainerType) {
  CNContainerTypeUnassigned = 0,
  CNContainerTypeLocal,
  CNContainerTypeExchange,
  CNContainerTypeCardDAV,
};
@interface CNContainer : NSObject <NSCopying>  // there is one, the phone's own
@property (copy, nonatomic, readonly) NSString *identifier, *name;
@property (nonatomic, readonly) CNContainerType type;
+ (NSPredicate *)predicateForContainersWithIdentifiers:(NSArray<NSString *> *)identifiers;
+ (NSPredicate *)predicateForContainerOfContactWithIdentifier:(NSString *)contactIdentifier;
+ (NSPredicate *)predicateForContainerOfGroupWithIdentifier:(NSString *)groupIdentifier;
@end
@interface CNGroup : NSObject <NSCopying, NSMutableCopying, NSSecureCoding> {
 @protected
  NSString *_identifier, *_name;
}
@property (copy, nonatomic, readonly) NSString *identifier, *name;
+ (NSPredicate *)predicateForGroupsWithIdentifiers:(NSArray<NSString *> *)identifiers;
+ (NSPredicate *)predicateForSubgroupsInGroupWithIdentifier:(NSString *)parentGroupIdentifier;
+ (NSPredicate *)predicateForGroupsInContainerWithIdentifier:(NSString *)containerIdentifier;
@end
@interface CNMutableGroup : CNGroup
@property (copy, nonatomic) NSString *name;
@end
@interface CNSaveRequest : NSObject
- (void)addContact:(CNMutableContact *)contact toContainerWithIdentifier:(nullable NSString *)identifier;
- (void)updateContact:(CNMutableContact *)contact;
- (void)deleteContact:(CNMutableContact *)contact;
- (void)addGroup:(CNMutableGroup *)group toContainerWithIdentifier:(nullable NSString *)identifier;
- (void)updateGroup:(CNMutableGroup *)group;
- (void)deleteGroup:(CNMutableGroup *)group;
- (void)addSubgroup:(CNGroup *)subgroup toGroup:(CNGroup *)group;
- (void)removeSubgroup:(CNGroup *)subgroup fromGroup:(CNGroup *)group;
- (void)addMember:(CNContact *)contact toGroup:(CNGroup *)group;
- (void)removeMember:(CNContact *)contact fromGroup:(CNGroup *)group;
@end
FOUNDATION_EXPORT NSString *const CNContactStoreDidChangeNotification;
@interface CNContactStore : NSObject
+ (CNAuthorizationStatus)authorizationStatusForEntityType:(CNEntityType)entityType;
- (void)requestAccessForEntityType:(CNEntityType)entityType
                 completionHandler:(void (^)(BOOL granted, NSError *_Nullable error))completionHandler;
- (nullable NSArray<CNContact *> *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate
                                                        keysToFetch:(NSArray<id<CNKeyDescriptor>> *)keys
                                                              error:(NSError *_Nullable *_Nullable)error;
- (nullable CNContact *)unifiedContactWithIdentifier:(NSString *)identifier
                                         keysToFetch:(NSArray<id<CNKeyDescriptor>> *)keys
                                               error:(NSError *_Nullable *_Nullable)error;
- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)fetchRequest
                                    error:(NSError *_Nullable *_Nullable)error
                               usingBlock:(void (^)(CNContact *contact, BOOL *stop))block;
- (BOOL)executeSaveRequest:(CNSaveRequest *)saveRequest error:(NSError *_Nullable *_Nullable)error;
- (NSString *)defaultContainerIdentifier;
- (nullable NSArray<CNGroup *> *)groupsMatchingPredicate:(nullable NSPredicate *)predicate error:(NSError *_Nullable *_Nullable)error;
- (nullable NSArray<CNContainer *> *)containersMatchingPredicate:(nullable NSPredicate *)predicate
                                                          error:(NSError *_Nullable *_Nullable)error;
@end
NS_ASSUME_NONNULL_END
#endif
