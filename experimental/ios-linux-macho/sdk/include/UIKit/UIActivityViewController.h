#ifndef APX_UIACTIVITYVIEWCONTROLLER_H
#define APX_UIACTIVITYVIEWCONTROLLER_H
#import <UIKit/UIViewController.h>
typedef NSString *UIActivityType NS_TYPED_EXTENSIBLE_ENUM;
UIKIT_EXTERN UIActivityType const UIActivityTypePostToFacebook, UIActivityTypePostToTwitter, UIActivityTypeMessage,
    UIActivityTypeMail, UIActivityTypePrint, UIActivityTypeCopyToPasteboard, UIActivityTypeAssignToContact,
    UIActivityTypeSaveToCameraRoll, UIActivityTypeAddToReadingList, UIActivityTypeAirDrop;
typedef NS_ENUM(NSInteger, UIActivityCategory) { UIActivityCategoryAction, UIActivityCategoryShare };
@interface UIActivity : NSObject
@property (class, nonatomic, readonly) UIActivityCategory activityCategory;
@property (nonatomic, readonly) UIActivityType activityType;
@property (nonatomic, readonly) NSString *activityTitle;
@property (nonatomic, readonly) UIImage *activityImage;
- (BOOL)canPerformWithActivityItems:(NSArray *)activityItems;
- (void)prepareWithActivityItems:(NSArray *)activityItems;
- (void)performActivity;
- (void)activityDidFinish:(BOOL)completed;
@end
@protocol UIActivityItemSource <NSObject>
@required
- (id)activityViewControllerPlaceholderItem:(UIViewController *)activityViewController;
- (id)activityViewController:(UIViewController *)activityViewController itemForActivityType:(UIActivityType)activityType;
@end
@interface UIActivityItemProvider : NSOperation <UIActivityItemSource>
- (instancetype)initWithPlaceholderItem:(id)placeholderItem NS_DESIGNATED_INITIALIZER;
@property (nonatomic, readonly) id placeholderItem;
@property (nonatomic, readonly) UIActivityType activityType;
@property (nonatomic, readonly) id item;
@end
typedef void (^UIActivityViewControllerCompletionHandler)(UIActivityType activityType, BOOL completed);
typedef void (^UIActivityViewControllerCompletionWithItemsHandler)(UIActivityType activityType, BOOL completed,
                                                                   NSArray *returnedItems, NSError *activityError);
@interface UIActivityViewController : UIViewController
- (instancetype)initWithActivityItems:(NSArray *)activityItems
                applicationActivities:(NSArray<__kindof UIActivity *> *)applicationActivities;
@property (nonatomic, copy) UIActivityViewControllerCompletionWithItemsHandler completionWithItemsHandler;
@property (nonatomic, copy) UIActivityViewControllerCompletionHandler completionHandler;  // deprecated, called without the other
@property (nonatomic, copy) NSArray<UIActivityType> *excludedActivityTypes;
@end
#endif
