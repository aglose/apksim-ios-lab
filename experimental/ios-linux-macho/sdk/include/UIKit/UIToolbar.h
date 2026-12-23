#ifndef APX_UITOOLBAR_H
#define APX_UITOOLBAR_H
#import <UIKit/UIBarAppearance.h>
#import <UIKit/UIView.h>
@protocol UIToolbarDelegate <UIBarPositioningDelegate>
@end
@interface UIToolbar : UIView <UIBarPositioning>
@property (nonatomic) UIBarStyle barStyle;
@property (nonatomic, copy) NSArray<UIBarButtonItem *> *items;
@property (nonatomic, getter=isTranslucent) BOOL translucent;
- (void)setItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated;
@property (nonatomic, strong) UIColor *tintColor, *barTintColor;
- (void)setBackgroundImage:(UIImage *)image forToolbarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)barMetrics;
- (UIImage *)backgroundImageForToolbarPosition:(UIBarPosition)position barMetrics:(UIBarMetrics)barMetrics;
- (void)setShadowImage:(UIImage *)image forToolbarPosition:(UIBarPosition)position;
- (UIImage *)shadowImageForToolbarPosition:(UIBarPosition)position;
@property (nonatomic, weak) id<UIToolbarDelegate> delegate;
@property (nonatomic, copy) UIToolbarAppearance *standardAppearance, *compactAppearance, *scrollEdgeAppearance;
@end
#endif
