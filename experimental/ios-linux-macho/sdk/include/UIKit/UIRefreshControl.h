#ifndef APX_UIREFRESHCONTROL_H
#define APX_UIREFRESHCONTROL_H
#import <UIKit/UIControl.h>
#import <UIKit/UIScrollView.h>
#import <UIKit/UIColor.h>
@interface UIRefreshControl : UIControl
- (instancetype)init;
- (instancetype)initWithFrame:(CGRect)frame primaryAction:(UIAction *)primaryAction;
@property (nonatomic, readonly, getter=isRefreshing) BOOL refreshing;
@property (nonatomic, strong) UIColor *tintColor;
@property (nonatomic, strong) NSAttributedString *attributedTitle;
- (void)beginRefreshing;
- (void)endRefreshing;
@end
@interface UIScrollView (UIRefreshControl)
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@end
#endif
