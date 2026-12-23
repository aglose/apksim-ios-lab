#ifndef APX_UITABLEVIEWHEADERFOOTERVIEW_H
#define APX_UITABLEVIEWHEADERFOOTERVIEW_H
#import <UIKit/UIView.h>
#import <UIKit/UILabel.h>
#import <UIKit/UIContentConfiguration.h>
@interface UITableViewHeaderFooterView : UIView
- (instancetype)initWithReuseIdentifier:(NSString *)reuseIdentifier;
@property (nonatomic, readonly, strong) UILabel *textLabel, *detailTextLabel;
@property (nonatomic, readonly, strong) UIView *contentView;
@property (nonatomic, strong) UIView *backgroundView;
@property (nonatomic, readonly, copy) NSString *reuseIdentifier;
- (void)prepareForReuse;
@property (nonatomic, copy) id<UIContentConfiguration> contentConfiguration;
- (UIListContentConfiguration *)defaultContentConfiguration;
@property (nonatomic, copy) UIBackgroundConfiguration *backgroundConfiguration;
@end
#endif
