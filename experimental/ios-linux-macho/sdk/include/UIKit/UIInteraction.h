#ifndef APX_UIINTERACTION_H
#define APX_UIINTERACTION_H
#import <UIKit/UIView.h>
#import <UIKit/UIMenu.h>
@class UIContextMenuInteraction, UITargetedPreview;
@protocol UIContextMenuInteractionDelegate <NSObject>
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location;
@end
@interface UIContextMenuInteraction : NSObject <UIInteraction>
@property (nonatomic, weak, readonly) id<UIContextMenuInteractionDelegate> delegate;
@property (nonatomic, weak, readonly) UIView *view;
- (instancetype)initWithDelegate:(id<UIContextMenuInteractionDelegate>)delegate;
- (void)dismissMenu;
@end
#endif
