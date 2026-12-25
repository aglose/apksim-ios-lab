// The traits by name: those of the system, and those that an app defines.
#ifndef UITRAITS_PRIVATE_H
#define UITRAITS_PRIVATE_H
#import <ApxTraits.h>
#import <UIKit/UIKit.h>
NSString *ApxTraitIdentifier(UITrait trait);
NSArray<NSString *> *ApxTraitIdentifiers(NSArray<UITrait> *traits);  // of a list, in its order
@interface UITraitCollection (ApxValues)
- (BOOL)_apxDiffers:(UITraitCollection *)other in:(NSString *)identifier;
- (void)_apxChanged;                 // after each trait that is set
@end
void ApxTellTraits(id owner, UITraitCollection *before, UITraitCollection *now);  // those who asked for one that differs
UITraitCollection *ApxOverridesOf(id owner);  // what it sets for itself and what is in it, or nil
UITraitCollection *ApxMergedTraits(UITraitCollection *outer, UITraitCollection *inner);  // nil: nothing
#endif
