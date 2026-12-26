#ifndef APX_SAFARISERVICES_H
#define APX_SAFARISERVICES_H
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const SFErrorDomain, SFAuthenticationErrorDomain, SFContentBlockerErrorDomain;
FOUNDATION_EXPORT NSString *const SFExtensionMessageKey, *const SFExtensionProfileKey;
typedef NS_ENUM(NSInteger, SFSafariViewControllerDismissButtonStyle) {
  SFSafariViewControllerDismissButtonStyleDone,
  SFSafariViewControllerDismissButtonStyleClose,
  SFSafariViewControllerDismissButtonStyleCancel,
};
@interface SFSafariViewControllerConfiguration : NSObject <NSCopying>
@property (nonatomic) BOOL entersReaderIfAvailable;
@property (nonatomic) BOOL barCollapsingEnabled;
@end
@class SFSafariViewController;
@protocol SFSafariViewControllerDelegate <NSObject>
@optional
- (NSArray<UIActivity *> *)safariViewController:(SFSafariViewController *)controller
                          activityItemsForURL:(NSURL *)URL
                                        title:(nullable NSString *)title;
- (void)safariViewControllerDidFinish:(SFSafariViewController *)controller;
- (void)safariViewController:(SFSafariViewController *)controller didCompleteInitialLoad:(BOOL)didLoadSuccessfully;
- (void)safariViewController:(SFSafariViewController *)controller initialLoadDidRedirectToURL:(NSURL *)URL;
- (void)safariViewControllerWillOpenInBrowser:(SFSafariViewController *)controller;
@end
@interface SFSafariViewController : UIViewController  // shows the address, not the page
- (instancetype)initWithURL:(NSURL *)URL;
- (instancetype)initWithURL:(NSURL *)URL configuration:(SFSafariViewControllerConfiguration *)configuration;
- (instancetype)initWithURL:(NSURL *)URL entersReaderIfAvailable:(BOOL)entersReaderIfAvailable;
@property (nonatomic, weak, nullable) id<SFSafariViewControllerDelegate> delegate;
@property (nonatomic, readonly, copy) SFSafariViewControllerConfiguration *configuration;
@property (nonatomic, nullable) UIColor *preferredBarTintColor;
@property (nonatomic, nullable) UIColor *preferredControlTintColor;
@property (nonatomic) SFSafariViewControllerDismissButtonStyle dismissButtonStyle;
@end
NS_ASSUME_NONNULL_END
#endif
