#ifndef APX_UIACCESSIBILITYELEMENT_H
#define APX_UIACCESSIBILITYELEMENT_H
#import <UIKit/UIAccessibility.h>
#import <UIKit/UIResponder.h>
@interface UIAccessibilityElement : UIResponder <UIAccessibilityIdentification>
- (instancetype)initWithAccessibilityContainer:(id)container;
@property(nonatomic, weak) id accessibilityContainer;
@property(nonatomic) CGRect accessibilityFrameInContainerSpace;
@end
#endif
