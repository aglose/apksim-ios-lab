#import <WebKit/WebKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "ApxSystem_Private.h"

@interface NSURLSessionTask (ApxInternal)
- (void)_apxResume;
@end

@interface WKFrameInfo ()
@property (nonatomic, readwrite, getter=isMainFrame) BOOL mainFrame;
@property (nonatomic, readwrite, copy) NSURLRequest *request;
@property (nonatomic, readwrite, weak) WKWebView *webView;
@end
@interface WKNavigationAction ()
@property (nonatomic, readwrite, copy) WKFrameInfo *sourceFrame, *targetFrame;
@property (nonatomic, readwrite) WKNavigationType navigationType;
@property (nonatomic, readwrite, copy) NSURLRequest *request;
@end
@interface WKNavigationResponse ()
@property (nonatomic, readwrite, getter=isForMainFrame) BOOL forMainFrame;
@property (nonatomic, readwrite, copy) NSURLResponse *response;
@property (nonatomic, readwrite) BOOL canShowMIMEType;
@end
@interface WKBackForwardListItem ()
@property (readwrite, copy) NSURL *URL, *initialURL;
@property (readwrite, copy) NSString *title;
@property (nonatomic, copy) NSURLRequest *request;
@property (nonatomic, copy) NSData *data;  // of a page that the app gave
@property (nonatomic, copy) NSString *type;
@property (nonatomic) NSStringEncoding _apxEncoding;
@property (nonatomic) id _apxPage;  // the same for all #places in a page
@end
@interface WKBackForwardList ()
@property (nonatomic, readonly) NSMutableArray<WKBackForwardListItem *> *items;
@property (nonatomic) NSInteger index;
@end
