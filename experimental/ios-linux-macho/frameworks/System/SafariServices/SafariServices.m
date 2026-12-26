#import <SafariServices/SafariServices.h>
#import <WebKit/WebKit.h>
#import "ApxSystem_Private.h"

NSString *const SFErrorDomain = @"SFErrorDomain",
                *const SFAuthenticationErrorDomain = @"com.apple.SafariServices.Authentication",
                *const SFContentBlockerErrorDomain = @"SFContentBlockerErrorDomain";
NSString *const SFExtensionMessageKey = @"message", *const SFExtensionProfileKey = @"profile";

@implementation SFSafariViewControllerConfiguration
- (instancetype)init {
  if ((self = [super init])) _barCollapsingEnabled = YES;
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  SFSafariViewControllerConfiguration *c = [[self class] new];
  c.entersReaderIfAvailable = _entersReaderIfAvailable;
  c.barCollapsingEnabled = _barCollapsingEnabled;
  return c;
}
@end
@interface SFSafariViewController () <WKNavigationDelegate>
@end
@implementation SFSafariViewController {
  NSURL *_url;
  BOOL _loaded;
}
- (instancetype)initWithURL:(NSURL *)url configuration:(SFSafariViewControllerConfiguration *)configuration {
  NSString *scheme = url.scheme.lowercaseString;
  if (![scheme isEqual:@"http"] && ![scheme isEqual:@"https"])
    [NSException raise:NSInvalidArgumentException
                format:@"The specified URL has an unsupported scheme. Only HTTP and HTTPS URLs are "
                       @"supported."];
  if ((self = [super initWithNibName:nil bundle:nil])) {
    _url = [url copy];
    _configuration = [configuration copy];
    self.modalPresentationStyle = UIModalPresentationFullScreen;
  }
  return self;
}
- (instancetype)initWithURL:(NSURL *)url {
  return [self initWithURL:url configuration:[SFSafariViewControllerConfiguration new]];
}
- (instancetype)initWithURL:(NSURL *)url entersReaderIfAvailable:(BOOL)reader {
  SFSafariViewControllerConfiguration *c = [SFSafariViewControllerConfiguration new];
  c.entersReaderIfAvailable = reader;
  return [self initWithURL:url configuration:c];
}
- (void)viewDidLoad {
  [super viewDidLoad];
  WKWebView *web = ApxBrowserView(self.view.bounds, NO);
  web.navigationDelegate = self;
  NSString *const buttons[] = {@"Done", @"Close", @"Cancel"};
  __weak SFSafariViewController *weak = self;
  ApxPlaceholder(self, _url.host ?: @"", buttons[MIN(2, (NSUInteger)_dismissButtonStyle)], web, nil,
                 ^{ [weak _apxFinish]; });
  [web loadRequest:[NSURLRequest requestWithURL:_url]];
}
- (void)_apxFinish {
  id<SFSafariViewControllerDelegate> d = _delegate;
  ApxDismiss(self);
  if ([d respondsToSelector:@selector(safariViewControllerDidFinish:)]) [d safariViewControllerDidFinish:self];
}
- (void)_apxLoaded:(BOOL)success {
  if (_loaded) return;
  _loaded = YES;
  if ([_delegate respondsToSelector:@selector(safariViewController:didCompleteInitialLoad:)])
    [_delegate safariViewController:self didCompleteInitialLoad:success];
}
- (void)webView:(WKWebView *)web didReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation {
  if (!_loaded && [_delegate respondsToSelector:@selector(safariViewController:initialLoadDidRedirectToURL:)]) [_delegate safariViewController:self initialLoadDidRedirectToURL:web.URL];
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation { [self _apxLoaded:YES]; }
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
  UILabel *why = [[UILabel alloc] initWithFrame:CGRectInset(web.bounds, 24, 24)];
  why.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  why.numberOfLines = 0;
  why.textAlignment = NSTextAlignmentCenter;
  why.textColor = UIColor.secondaryLabelColor;
  why.text = [NSString
      stringWithFormat:@"Safari cannot open the page.\n\n%@\n\n%@", _url.absoluteString, error.localizedDescription];
  [web addSubview:why];
  [self _apxLoaded:NO];
}
@end
