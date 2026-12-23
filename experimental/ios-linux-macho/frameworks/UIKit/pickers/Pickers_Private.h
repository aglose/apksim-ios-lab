#import "Controls_Private.h"
@interface UIPickerView (ApxWheels)
- (BOOL)_apxTurns;  // a wheel is being moved by a finger or has not come to rest
// Turns a wheel to the first row with this title, as if by a finger, when there is one that does not show (Nodes.m).
- (BOOL)_apxRevealRow:(NSString *)title;
@end
