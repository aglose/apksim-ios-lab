#ifndef APX_UITABLEVIEWCONTROLLER_H
#define APX_UITABLEVIEWCONTROLLER_H
#import <UIKit/UIViewController.h>
#import <UIKit/UITableView.h>
#import <UIKit/UIRefreshControl.h>
@interface UITableViewController : UIViewController <UITableViewDelegate, UITableViewDataSource>
- (instancetype)initWithStyle:(UITableViewStyle)style;
- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil;
- (instancetype)initWithCoder:(NSCoder *)coder;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic) BOOL clearsSelectionOnViewWillAppear;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
@end
#endif
