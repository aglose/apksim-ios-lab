#ifndef APX_UIINTERACTION_H
#define APX_UIINTERACTION_H
#import <Foundation/Foundation.h>
@class UIView;
@protocol UIInteraction <NSObject>
@property(nonatomic, readonly, weak) __kindof UIView *view;
- (void)willMoveToView:(UIView *)view;
- (void)didMoveToView:(UIView *)view;
@end
#endif
