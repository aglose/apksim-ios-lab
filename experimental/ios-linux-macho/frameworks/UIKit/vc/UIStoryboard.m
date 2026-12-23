#import "VC_Private.h"

UINibOptionsKey const UINibExternalObjects = @"UINibExternalObjects";

@implementation NSObject (UINibLoadingAdditions)
- (void)awakeFromNib {}
- (void)prepareForInterfaceBuilder {}
@end

BOOL apx_load_controller_nib(UIViewController *vc) { return NO; }
void apx_perform_segue(UIViewController *vc, NSString *identifier, id sender) {
  [NSException raise:NSInvalidArgumentException
              format:@"Receiver (%@) has no segue with identifier '%@'", vc, identifier];
}
void apx_vc_status_bar_changed(void) {}
