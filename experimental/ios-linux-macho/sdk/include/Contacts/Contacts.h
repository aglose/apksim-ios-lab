#ifndef APX_CONTACTS_H
#define APX_CONTACTS_H
#import <Foundation/Foundation.h>
// The permission is asked for as on a phone; the address book is empty and keeps nothing.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CNErrorDomain;
typedef NS_ENUM(NSInteger, CNErrorCode) {
  CNErrorCodeCommunicationError = 1,
  CNErrorCodeDataAccessError = 2,
  CNErrorCodeAuthorizationDenied = 100,
  CNErrorCodeRecordDoesNotExist = 200,
  CNErrorCodePolicyViolation = 500,
};
typedef NS_ENUM(NSInteger, CNEntityType) { CNEntityTypeContacts };
typedef NS_ENUM(NSInteger, CNAuthorizationStatus) {
  CNAuthorizationStatusNotDetermined = 0,
  CNAuthorizationStatusRestricted,
  CNAuthorizationStatusDenied,
  CNAuthorizationStatusAuthorized,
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
@interface CNLabeledValue<ValueType> : NSObject <NSCopying>
+ (instancetype)labeledValueWithLabel:(nullable NSString *)label value:(ValueType)value;
- (instancetype)initWithLabel:(nullable NSString *)label value:(ValueType)value;
@property (copy, nonatomic, readonly) NSString *identifier;
@property (copy, nonatomic, readonly, nullable) NSString *label;
@property (copy, nonatomic, readonly) ValueType value;
+ (NSString *)localizedStringForLabel:(NSString *)label;
@end
@interface CNPhoneNumber : NSObject <NSCopying>
+ (nullable instancetype)phoneNumberWithStringValue:(NSString *)stringValue;
- (nullable instancetype)initWithStringValue:(NSString *)string;
@property (copy, nonatomic, readonly) NSString *stringValue;
@end
@interface CNPostalAddress : NSObject <NSCopying, NSMutableCopying> {
 @protected
  NSString *_street, *_city, *_state, *_postalCode, *_country, *_ISOCountryCode;
}
@property (copy, nonatomic, readonly) NSString *street, *city, *state, *postalCode, *country, *ISOCountryCode;
@end
@interface CNMutablePostalAddress : CNPostalAddress
@property (copy, nonatomic) NSString *street, *city, *state, *postalCode, *country, *ISOCountryCode;
@end
@interface CNContact : NSObject <NSCopying, NSMutableCopying> {
 @protected
  NSMutableDictionary<NSString *, id> *_values;
}
@property (copy, nonatomic, readonly) NSString *identifier;
@property (nonatomic, readonly) CNContactType contactType;
@property (copy, nonatomic, readonly) NSString *namePrefix, *givenName, *middleName, *familyName, *nameSuffix,
    *nickname, *organizationName, *departmentName, *jobTitle, *note;
@property (copy, nonatomic, readonly, nullable) NSData *imageData;
@property (copy, nonatomic, readonly, nullable) NSData *thumbnailImageData;
@property (nonatomic, readonly) BOOL imageDataAvailable;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNPhoneNumber *> *> *phoneNumbers;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<NSString *> *> *emailAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<CNPostalAddress *> *> *postalAddresses;
@property (copy, nonatomic, readonly) NSArray<CNLabeledValue<NSString *> *> *urlAddresses;
@property (copy, nonatomic, readonly, nullable) NSDateComponents *birthday;
- (BOOL)isKeyAvailable:(NSString *)key;
- (BOOL)areKeysAvailable:(NSArray<id<CNKeyDescriptor>> *)keyDescriptors;
+ (NSPredicate *)predicateForContactsMatchingName:(NSString *)name;
+ (NSPredicate *)predicateForContactsWithIdentifiers:(NSArray<NSString *> *)identifiers;
@end
@interface CNMutableContact : CNContact
@property (nonatomic) CNContactType contactType;
@property (copy, nonatomic) NSString *namePrefix, *givenName, *middleName, *familyName, *nameSuffix, *nickname,
    *organizationName, *departmentName, *jobTitle, *note;
@property (copy, nonatomic, nullable) NSData *imageData;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNPhoneNumber *> *> *phoneNumbers;
@property (copy, nonatomic) NSArray<CNLabeledValue<NSString *> *> *emailAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<CNPostalAddress *> *> *postalAddresses;
@property (copy, nonatomic) NSArray<CNLabeledValue<NSString *> *> *urlAddresses;
@property (copy, nonatomic, nullable) NSDateComponents *birthday;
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
typedef NS_ENUM(NSInteger, CNContactSortOrder) {
  CNContactSortOrderNone,
  CNContactSortOrderUserDefault,
  CNContactSortOrderGivenName,
  CNContactSortOrderFamilyName,
};
@interface CNContactFetchRequest : NSObject
- (instancetype)initWithKeysToFetch:(NSArray<id<CNKeyDescriptor>> *)keysToFetch;
@property (copy, nonatomic, nullable) NSPredicate *predicate;
@property (copy, nonatomic) NSArray<id<CNKeyDescriptor>> *keysToFetch;
@property (nonatomic) BOOL unifyResults;
@property (nonatomic) CNContactSortOrder sortOrder;
@end
@interface CNSaveRequest : NSObject
- (void)addContact:(CNMutableContact *)contact toContainerWithIdentifier:(nullable NSString *)identifier;
- (void)updateContact:(CNMutableContact *)contact;
- (void)deleteContact:(CNMutableContact *)contact;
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
@end
NS_ASSUME_NONNULL_END
#endif
