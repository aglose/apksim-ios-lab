// What a server, or the network in between, may not do to an app: where redirects lead, who gets a cookie, and
// connections that the app has refused. And the old NSURLConnection, whose delegate decides about the same things.
#import "Net.h"
#import <Security/Security.h>

static NSURLSession *with(id delegate) {
  NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  return [NSURLSession sessionWithConfiguration:c delegate:delegate delegateQueue:nil];
}
static NSString *redirectTo(NSString *url) {
  NSString *q = [url stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
  return [@"/redirect/1?to=" stringByAppendingString:q];
}

// ---- Redirects ----
@interface Guide : NSObject <NSURLSessionTaskDelegate>
@property(copy) NSURLRequest * (^choose)(NSURLRequest *);
@property(strong) NSURL *proposed;
@end
@implementation Guide
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t willPerformHTTPRedirection:(NSHTTPURLResponse *)r
        newRequest:(NSURLRequest *)q completionHandler:(void (^)(NSURLRequest *))done {
  self.proposed = q.URL;
  done(self.choose(q));
}
@end
// hop://here/to?URL redirects to that URL, everything else at hop: is "landed".
static NSHTTPURLResponse *answer(NSURL *u, int status) {
  return [[NSHTTPURLResponse alloc] initWithURL:u statusCode:status HTTPVersion:@"HTTP/1.1" headerFields:@{}];
}
@interface Hop : NSURLProtocol
@end
@implementation Hop
+ (BOOL)canInitWithRequest:(NSURLRequest *)r { return [r.URL.scheme isEqualToString:@"hop"]; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r { return r; }
- (void)startLoading {
  NSURL *u = self.request.URL;
  if ([u.path isEqualToString:@"/to"]) {
    NSURLRequest *next = [NSURLRequest requestWithURL:[NSURL URLWithString:u.query.stringByRemovingPercentEncoding]];
    [self.client URLProtocol:self wasRedirectedToRequest:next redirectResponse:answer(u, 302)];
    return;
  }
  [self.client URLProtocol:self didReceiveResponse:answer(u, 200) cacheStoragePolicy:NSURLCacheStorageNotAllowed];
  [self.client URLProtocol:self didLoadData:[@"landed" dataUsingEncoding:NSUTF8StringEncoding]];
  [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end
static NSURL *hop(NSString *to) {
  NSString *q = [to stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
  return [NSURL URLWithString:[@"hop://here/to?" stringByAppendingString:q]];
}

void CheckRedirects(void) {
  NSURL *file = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"secret.txt"];
  [@"secret" writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  NSURLSession *s = fresh();
  NSArray *others = @[@"FILE:///etc/passwd", @"data:text/plain,made%20up", @"about:blank", @"foo://bar"];
  for (NSString *to in [others arrayByAddingObject:file.absoluteString]) {
    Answer *a = get(s, redirectTo(to));
    EQI(a.error.code, NSURLErrorUnsupportedURL);
    EQ([a.error.userInfo[NSURLErrorFailingURLErrorKey] absoluteString], to);
    EQ(a.text, nil);
  }
  EQ(get(s, redirectTo(at(@"/text").absoluteString)).text, @"hello");
  __block NSURL *kept = nil;
  __block NSError *error = nil;
  NSURL *download = at(redirectTo(file.absoluteString));
  [[s downloadTaskWithURL:download completionHandler:^(NSURL *where, NSURLResponse *r, NSError *e) {
    kept = where;
    error = e;
  }] resume];
  OK(Wait(10, ^{ return (BOOL)(error || kept); }));
  EQ(kept, nil);
  EQI(error.code, NSURLErrorUnsupportedURL);

  // The delegate hears of every address, as apps need it that wait for a sign-in page to lead back to them, and may
  // keep the response. What it lets through is judged all the same, and so is what it makes up.
  Guide *guide = [Guide new];
  s = with(guide);
  guide.choose = ^(NSURLRequest *r) { return (NSURLRequest *)nil; };
  Answer *a = get(s, redirectTo(@"checknet://back?code=7"));
  EQ(guide.proposed.absoluteString, @"checknet://back?code=7");
  EQI(a.response.statusCode, 302);
  EQ(a.error, nil);
  guide.choose = ^(NSURLRequest *r) { return r; };
  EQI(get(s, redirectTo(file.absoluteString)).error.code, NSURLErrorUnsupportedURL);
  EQ(guide.proposed, file);
  EQ(get(s, @"/redirect/1").text, @"hello");
  guide.choose = ^(NSURLRequest *r) { return [NSURLRequest requestWithURL:file]; };
  EQI(get(s, @"/redirect/1").error.code, NSURLErrorUnsupportedURL);

  // An app's own protocol leads to its own scheme and to the web, but not to a file: it may be passing on what a server
  // said.
  NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  c.protocolClasses = @[[Hop class]];
  s = [NSURLSession sessionWithConfiguration:c];
  EQ(get(s, hop(@"hop://here/there")).text, @"landed");
  EQ(get(s, hop(at(@"/text").absoluteString)).text, @"hello");
  a = get(s, hop(file.absoluteString));
  EQI(a.error.code, NSURLErrorUnsupportedURL);
  EQ(a.text, nil);
  EQI(get(s, hop(@"data:,x")).error.code, NSURLErrorUnsupportedURL);
  EQI(get(s, redirectTo(@"hop://here/there")).error.code, NSURLErrorUnsupportedURL);
  EQ(get(s, file).text, @"secret");  // the app itself may
}
