#ifndef APX_CONTACTSUI_H
#define APX_CONTACTSUI_H
#import <Contacts/Contacts.h>
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@class CNContactPickerViewController;
@interface CNContactProperty : NSObject
@property (nonatomic, readonly, copy) CNContact *contact;
@property (nonatomic, readonly, copy) NSString *key;
@property (nonatomic, readonly, nullable) id value;
@end
@protocol CNContactPickerDelegate <NSObject>
@optional
- (void)contactPickerDidCancel:(CNContactPickerViewController *)picker;
- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContact:(CNContact *)contact;
- (void)contactPicker:(CNContactPickerViewController *)picker
    didSelectContactProperty:(CNContactProperty *)contactProperty;
- (void)contactPicker:(CNContactPickerViewController *)picker didSelectContacts:(NSArray<CNContact *> *)contacts;
@end
@interface CNContactPickerViewController : UIViewController  // an empty address book; Cancel ends it
@property (nonatomic, copy, nullable) NSArray<NSString *> *displayedPropertyKeys;
@property (nonatomic, weak, nullable) id<CNContactPickerDelegate> delegate;
@property (nonatomic, copy, nullable) NSPredicate *predicateForEnablingContact;
@property (nonatomic, copy, nullable) NSPredicate *predicateForSelectionOfContact;
@property (nonatomic, copy, nullable) NSPredicate *predicateForSelectionOfProperty;
@end
NS_ASSUME_NONNULL_END
#endif
