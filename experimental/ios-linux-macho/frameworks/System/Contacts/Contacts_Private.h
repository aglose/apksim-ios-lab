// What the contacts, their store and the picker share.
#import <Contacts/Contacts.h>
#import "ApxSystem_Private.h"

extern NSString *const ApxContactContainer;
NSSet<NSString *> *ApxContactKeys(NSArray *descriptors);  // the names of the properties, and "identifier"
NSArray<CNContact *> *ApxContactsAll(void);  // whoever asks: the store looks at the permission, the picker needs none
NSDictionary<NSString *, NSDictionary *> *ApxContactGroups(void);  // by identifier, "members" are those of contacts; another object after each change
@interface CNContact (Apx)
- (id)_apxAs:(Class)type;
- (CNContact *)_apxWithKeys:(NSSet<NSString *> *)keys as:(Class)type;
- (CNContact *)_apxWhole;  // to be kept: what it was fetched without is empty
- (CNContact *)_apxChangedBy:(CNContact *)edited;
- (void)_apxSet:(id)value for:(NSString *)key;
@end
