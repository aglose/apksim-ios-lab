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

// ---- Cookies ----
void CheckCookies(void) {
  // Host, the Domain attribute, and the cookie's domain or "" when it is refused (RFC 6265, 5.3)
  static const char *const rows[][3] = {
      {"www.example.com", "example.com", ".example.com"}, {"www.example.com", ".example.com", ".example.com"},
      {"www.example.com", "WWW.Example.com", ".www.example.com"}, {"example.com", "example.com", ".example.com"},
      {"www.example.com", "com", ""}, {"www.example.com", ".com", ""}, {"example.com", ".com", ""},
      {"www.example.com", ".com.", ""}, {"shop.example.co.uk", ".co.uk", ""}, {"shop.example.co.uk", "co.uk", ""},
      {"shop.example.co.uk", "example.co.uk", ".example.co.uk"}, {"example.com.au", ".com.au", ""},
      {"a.or.jp", "or.jp", ""}, {"mine.github.io", ".github.io", ""},
      {"mine.github.io", "mine.github.io", ".mine.github.io"}, {"www.example.com", "ample.com", ""},
      {"www.example.com", "other.example.com", ""}, {"example.com", "www.example.com", ""},
      {"www.example.com", "example.org", ""},
      // A suffix that is the host itself makes a cookie of that host alone; so does an attribute that says nothing.
      {"localhost", "localhost", "localhost"}, {"localhost", ".localhost", "localhost"}, {"co.uk", "co.uk", "co.uk"},
      {"www.example.com", "", "www.example.com"}, {"www.example.com", ".", "www.example.com"},
      {"127.0.0.1", "127.0.0.1", "127.0.0.1"}, {"127.0.0.1", "0.0.1", ""}, {"127.0.0.1", ".0.0.1", ""},
      {"10.0.0.1", "example.com", ""}};
  for (size_t i = 0; i < sizeof rows / sizeof *rows; i++) {
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://%s/", rows[i][0]]];
    NSDictionary *fields = @{@"Set-Cookie" : [NSString stringWithFormat:@"session=x; Domain=%s", rows[i][1]]};
    NSString *domain = [NSHTTPCookie cookiesWithResponseHeaderFields:fields forURL:u].firstObject.domain;
    gChecks++;
    if (![domain ?: @"" isEqual:@(rows[i][2])])
      Report(__FILE__, __LINE__, [NSString stringWithFormat:@"%s sets a cookie for %s", rows[i][0], rows[i][1]],
             [NSString stringWithFormat:@"got %@, want %s", domain, rows[i][2]]);
  }
  NSHTTPCookieStorage *jar = NSURLSessionConfiguration.ephemeralSessionConfiguration.HTTPCookieStorage;
  NSURL *from = [NSURL URLWithString:@"https://www.example.com/"];
  NSDictionary *fields = @{@"Set-Cookie" : @"a=1; Domain=.com, b=2; Domain=example.com, c=3"};
  [jar setCookies:[NSHTTPCookie cookiesWithResponseHeaderFields:fields forURL:from] forURL:from mainDocumentURL:nil];
  NSUInteger (^to)(NSString *) = ^(NSString *host) {
    return [jar cookiesForURL:[NSURL URLWithString:[NSString stringWithFormat:@"https://%@/", host]]].count;
  };
  EQI(to(@"www.example.com"), 2);
  EQI(to(@"example.com"), 1);
  EQI(to(@"a.b.example.com"), 1);
  EQI(to(@"badexample.com"), 0);
  EQI(to(@"other.com"), 0);
}

// ---- A server that the app does not trust ----
static NSURL *secure(NSString *path) {
  return [NSURL URLWithString:[env("CHECKNET_TLS") stringByAppendingString:path]];
}
@interface Doorman : NSObject <NSURLSessionDelegate>
@property int asked;
@property NSURLSessionAuthChallengeDisposition answer;
@property(strong) NSURLSessionTask *cancels;  // instead of an answer
@end
@implementation Doorman
- (void)URLSession:(NSURLSession *)s didReceiveChallenge:(NSURLAuthenticationChallenge *)c
    completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))done {
  self.asked++;
  if (self.cancels) [self.cancels cancel];
  else done(self.answer, self.answer ? nil : [NSURLCredential credentialForTrust:c.protectionSpace.serverTrust]);
}
@end
void CheckRefused(void) {
  // Whatever the version of HTTP: the refused connection is gone, so the next request asks again and does not reach the
  // server either.
  NSDictionary *servers = @{@"/refused" : secure(@"/refused"), @"/two" : [NSURL URLWithString:env("CHECKNET_TWO")]};
  for (NSString *count in servers) {
    NSString *counter = [@"/count" stringByAppendingString:count];
    Doorman *doorman = [Doorman new];
    NSURLSession *s = with(doorman);
    int before = get(fresh(), counter).text.intValue;
    for (int i = 0; i < 3; i++) {
      doorman.answer = NSURLSessionAuthChallengeCancelAuthenticationChallenge;
      if (i == 2) doorman.answer = NSURLSessionAuthChallengeRejectProtectionSpace;
      EQI(get(s, servers[count]).error.code, NSURLErrorCancelled);
      EQI(doorman.asked, i + 1);
    }
    __block NSError *error = nil;
    doorman.cancels = [s dataTaskWithURL:servers[count] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
      error = e;
    }];
    [doorman.cancels resume];
    OK(Wait(10, ^{ return (BOOL)(error != nil); }));
    EQI(error.code, NSURLErrorCancelled);
    doorman.cancels = nil;
    EQI(get(fresh(), counter).text.intValue, before);
    doorman.answer = NSURLSessionAuthChallengeUseCredential;
    doorman.asked = 0;
    EQI(get(s, servers[count]).data.length > 0, YES);
    EQI(get(s, servers[count]).data.length > 0, YES);
    EQI(doorman.asked, 1);  // one that was accepted stays open
    EQI(get(fresh(), counter).text.intValue, before + 2);
  }
}
