#ifndef APX_UITEXTINPUTTRAITS_H
#define APX_UITEXTINPUTTRAITS_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
typedef NS_ENUM(NSInteger, UITextAutocapitalizationType) {
  UITextAutocapitalizationTypeNone, UITextAutocapitalizationTypeWords, UITextAutocapitalizationTypeSentences,
  UITextAutocapitalizationTypeAllCharacters,
};
typedef NS_ENUM(NSInteger, UITextAutocorrectionType) {
  UITextAutocorrectionTypeDefault, UITextAutocorrectionTypeNo, UITextAutocorrectionTypeYes,
};
typedef NS_ENUM(NSInteger, UITextSpellCheckingType) {
  UITextSpellCheckingTypeDefault, UITextSpellCheckingTypeNo, UITextSpellCheckingTypeYes,
};
typedef NS_ENUM(NSInteger, UITextSmartQuotesType) { UITextSmartQuotesTypeDefault, UITextSmartQuotesTypeNo, UITextSmartQuotesTypeYes };
typedef NS_ENUM(NSInteger, UITextSmartDashesType) { UITextSmartDashesTypeDefault, UITextSmartDashesTypeNo, UITextSmartDashesTypeYes };
typedef NS_ENUM(NSInteger, UITextSmartInsertDeleteType) {
  UITextSmartInsertDeleteTypeDefault, UITextSmartInsertDeleteTypeNo, UITextSmartInsertDeleteTypeYes,
};
typedef NS_ENUM(NSInteger, UITextInlinePredictionType) {
  UITextInlinePredictionTypeDefault, UITextInlinePredictionTypeNo, UITextInlinePredictionTypeYes,
};
typedef NS_ENUM(NSInteger, UIKeyboardType) {
  UIKeyboardTypeDefault, UIKeyboardTypeASCIICapable, UIKeyboardTypeNumbersAndPunctuation, UIKeyboardTypeURL,
  UIKeyboardTypeNumberPad, UIKeyboardTypePhonePad, UIKeyboardTypeNamePhonePad, UIKeyboardTypeEmailAddress,
  UIKeyboardTypeDecimalPad, UIKeyboardTypeTwitter, UIKeyboardTypeWebSearch, UIKeyboardTypeASCIICapableNumberPad,
  UIKeyboardTypeAlphabet = UIKeyboardTypeASCIICapable,
};
typedef NS_ENUM(NSInteger, UIKeyboardAppearance) {
  UIKeyboardAppearanceDefault, UIKeyboardAppearanceDark, UIKeyboardAppearanceLight,
  UIKeyboardAppearanceAlert = UIKeyboardAppearanceDark,
};
typedef NS_ENUM(NSInteger, UIReturnKeyType) {
  UIReturnKeyDefault, UIReturnKeyGo, UIReturnKeyGoogle, UIReturnKeyJoin, UIReturnKeyNext, UIReturnKeyRoute, UIReturnKeySearch,
  UIReturnKeySend, UIReturnKeyYahoo, UIReturnKeyDone, UIReturnKeyEmergencyCall, UIReturnKeyContinue,
};
typedef NSString *UITextContentType NS_TYPED_ENUM;
UIKIT_EXTERN UITextContentType const UITextContentTypeName, UITextContentTypeNamePrefix, UITextContentTypeGivenName,
    UITextContentTypeMiddleName, UITextContentTypeFamilyName, UITextContentTypeNameSuffix, UITextContentTypeNickname,
    UITextContentTypeJobTitle, UITextContentTypeOrganizationName, UITextContentTypeLocation, UITextContentTypeFullStreetAddress,
    UITextContentTypeStreetAddressLine1, UITextContentTypeStreetAddressLine2, UITextContentTypeAddressCity,
    UITextContentTypeAddressState, UITextContentTypeAddressCityAndState, UITextContentTypeSublocality,
    UITextContentTypeCountryName, UITextContentTypePostalCode, UITextContentTypeTelephoneNumber, UITextContentTypeEmailAddress,
    UITextContentTypeURL, UITextContentTypeCreditCardNumber, UITextContentTypeUsername, UITextContentTypePassword,
    UITextContentTypeNewPassword, UITextContentTypeOneTimeCode;
@class UITextInputPasswordRules;
@protocol UITextInputTraits <NSObject>
@optional
@property (nonatomic) UITextAutocapitalizationType autocapitalizationType;
@property (nonatomic) UITextAutocorrectionType autocorrectionType;
@property (nonatomic) UITextSpellCheckingType spellCheckingType;
@property (nonatomic) UITextSmartQuotesType smartQuotesType;
@property (nonatomic) UITextSmartDashesType smartDashesType;
@property (nonatomic) UITextSmartInsertDeleteType smartInsertDeleteType;
@property (nonatomic) UITextInlinePredictionType inlinePredictionType;
@property (nonatomic) UIKeyboardType keyboardType;
@property (nonatomic) UIKeyboardAppearance keyboardAppearance;
@property (nonatomic) UIReturnKeyType returnKeyType;
@property (nonatomic) BOOL enablesReturnKeyAutomatically;
@property (nonatomic, getter=isSecureTextEntry) BOOL secureTextEntry;
@property (nonatomic, copy) UITextContentType textContentType;
@property (nonatomic, copy) UITextInputPasswordRules *passwordRules;
@end
@interface UITextInputPasswordRules : NSObject <NSSecureCoding, NSCopying>
@property (nonatomic, readonly) NSString *passwordRulesDescriptor;
+ (instancetype)passwordRulesWithDescriptor:(NSString *)passwordRulesDescriptor;
@end
#endif
