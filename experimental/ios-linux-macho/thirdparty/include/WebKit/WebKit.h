// What the libraries say to WebKit, which the runner does not have: with thirdparty/absent.tbd they compile and link, and the runner
// lists class WKWebView as a gap.
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@class WKNavigation, WKWebView;
@protocol WKNavigationDelegate <NSObject>
@optional
- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didCommitNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didFinishNavigation:(null_unspecified WKNavigation *)navigation;
@end
@interface WKWebViewConfiguration : NSObject <NSCopying>
@end
@interface WKWebView : UIView
- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration;
@property (nonatomic, weak, nullable) id<WKNavigationDelegate> navigationDelegate;
- (nullable WKNavigation *)loadRequest:(NSURLRequest *)request;
- (nullable WKNavigation *)loadHTMLString:(NSString *)string baseURL:(nullable NSURL *)baseURL;
- (nullable WKNavigation *)loadData:(NSData *)data MIMEType:(NSString *)type characterEncodingName:(NSString *)name baseURL:(NSURL *)baseURL;
- (void)stopLoading;
@end
NS_ASSUME_NONNULL_END
