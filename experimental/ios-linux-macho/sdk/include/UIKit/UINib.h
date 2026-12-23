#ifndef APX_UINIB_H
#define APX_UINIB_H
#import <Foundation/Foundation.h>
#import <UIKit/UIKitDefines.h>
typedef NSString *UINibOptionsKey NS_TYPED_ENUM;
UIKIT_EXTERN UINibOptionsKey const UINibExternalObjects;
@interface UINib : NSObject
+ (UINib *)nibWithNibName:(NSString *)name bundle:(NSBundle *)bundleOrNil;
+ (UINib *)nibWithData:(NSData *)data bundle:(NSBundle *)bundleOrNil;
- (NSArray *)instantiateWithOwner:(id)ownerOrNil options:(NSDictionary<UINibOptionsKey, id> *)optionsOrNil;
@end
@interface NSBundle (UINibLoadingAdditions)
- (NSArray *)loadNibNamed:(NSString *)name owner:(id)owner options:(NSDictionary<UINibOptionsKey, id> *)options;
@end
@interface NSObject (UINibLoadingAdditions)
- (void)awakeFromNib;
- (void)prepareForInterfaceBuilder;
@end
#ifndef IBOutlet
#define IBOutlet
#define IBAction void
#define IBInspectable
#define IBOutletCollection(ClassName)
#define IB_DESIGNABLE
#endif
#endif
