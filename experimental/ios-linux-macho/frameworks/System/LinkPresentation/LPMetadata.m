// https://developer.apple.com/documentation/linkpresentation
// What a page says about itself: its title and icon in HTML, and the Open Graph protocol's properties (https://ogp.me).
#import <LinkPresentation/LinkPresentation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "LP_Private.h"
#import "apx.h"

NSErrorDomain const LPErrorDomain = @"LPErrorDomain";

static NSError *failure(LPErrorCode code, NSError *under) {
  return [NSError errorWithDomain:LPErrorDomain code:code userInfo:under ? @{NSUnderlyingErrorKey : under} : nil];
}

@implementation LPLinkMetadata
+ (BOOL)supportsSecureCoding {
  return YES;
}

- (id)copyWithZone:(NSZone *)zone {
  LPLinkMetadata *copy = [LPLinkMetadata new];
  copy.URL = _URL;
  copy.originalURL = _originalURL;
  copy.title = _title;
  copy.iconProvider = _iconProvider;
  copy.imageProvider = _imageProvider;
  copy.remoteVideoURL = _remoteVideoURL;
  copy.videoProvider = _videoProvider;
  return copy;
}

// A provider is kept as its data, when that can be had without waiting for the network.
static void keep(NSCoder *coder, NSItemProvider *provider, NSString *key) {
  NSString *type = provider.registeredTypeIdentifiers.firstObject;
  if (!type) return;
  __block NSData *data;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [provider loadDataRepresentationForTypeIdentifier:type
                                  completionHandler:^(NSData *loaded, NSError *error) {
                                    data = loaded;
                                    dispatch_semaphore_signal(done);
                                  }];
  dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC));
  if (!data) return;
  [coder encodeObject:data forKey:key];
  [coder encodeObject:type forKey:[key stringByAppendingString:@"Type"]];
}

static NSItemProvider *kept(NSCoder *coder, NSString *key) {
  NSData *data = [coder decodeObjectOfClass:NSData.class forKey:key];
  NSString *type = [coder decodeObjectOfClass:NSString.class forKey:[key stringByAppendingString:@"Type"]];
  return data && type ? ApxLinkProvider(data, type) : nil;
}

- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeObject:_URL forKey:@"URL"];
  [coder encodeObject:_originalURL forKey:@"originalURL"];
  [coder encodeObject:_title forKey:@"title"];
  [coder encodeObject:_remoteVideoURL forKey:@"remoteVideoURL"];
  keep(coder, _iconProvider, @"icon");
  keep(coder, _imageProvider, @"image");
}

- (instancetype)initWithCoder:(NSCoder *)coder {
  if (!(self = [super init])) return nil;
  _URL = [coder decodeObjectOfClass:NSURL.class forKey:@"URL"];
  _originalURL = [coder decodeObjectOfClass:NSURL.class forKey:@"originalURL"];
  _title = [coder decodeObjectOfClass:NSString.class forKey:@"title"];
  _remoteVideoURL = [coder decodeObjectOfClass:NSURL.class forKey:@"remoteVideoURL"];
  _iconProvider = kept(coder, @"icon");
  _imageProvider = kept(coder, @"image");
  return self;
}

- (NSString *)description {
  return [NSString stringWithFormat:@"<LPLinkMetadata: %p; title = %@; URL = %@>", self, _title, _URL];
}
@end

NSItemProvider *ApxLinkProvider(NSData *data, NSString *type) {
  NSItemProvider *provider = [NSItemProvider new];
  [provider registerDataRepresentationForTypeIdentifier:type
                                             visibility:NSItemProviderRepresentationVisibilityAll
                                            loadHandler:^NSProgress *(void (^done)(NSData *, NSError *)) {
                                              done(data, nil);
                                              return nil;
                                            }];
  return provider;
}

// ---- The page ----

static NSString *unescaped(NSString *text) {
  if (!text) return nil;
  if ([text containsString:@"&"]) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      names = @{
        @"amp" : @"&", @"lt" : @"<", @"gt" : @">", @"quot" : @"\"", @"apos" : @"'", @"nbsp" : @"\u00a0", @"ndash" : @"\u2013",
        @"mdash" : @"\u2014", @"lsquo" : @"\u2018", @"rsquo" : @"\u2019", @"ldquo" : @"\u201c", @"rdquo" : @"\u201d",
        @"hellip" : @"\u2026", @"middot" : @"\u00b7", @"bull" : @"\u2022", @"copy" : @"\u00a9", @"reg" : @"\u00ae",
        @"trade" : @"\u2122", @"laquo" : @"\u00ab", @"raquo" : @"\u00bb"
      };
    });
    NSMutableString *out = [NSMutableString new];
    NSScanner *scanner = [NSScanner scannerWithString:text];
    scanner.charactersToBeSkipped = nil;
    while (!scanner.atEnd) {
      NSString *plain;
      if ([scanner scanUpToString:@"&" intoString:&plain]) [out appendString:plain];
      if (![scanner scanString:@"&" intoString:NULL]) break;
      NSUInteger at = scanner.scanLocation;
      NSString *name;
      if ([scanner scanUpToString:@";" intoString:&name] && name.length < 10 && [scanner scanString:@";" intoString:NULL]) {
        unsigned value = 0;
        NSString *lower = name.lowercaseString;
        if ([lower hasPrefix:@"#x"]) [[NSScanner scannerWithString:[name substringFromIndex:2]] scanHexInt:&value];
        else if ([lower hasPrefix:@"#"]) value = (unsigned)[name substringFromIndex:1].integerValue;
        if (value && value < 0x110000 && !(value >= 0xd800 && value < 0xe000)) {
          UTF32Char character = value;
          [out appendString:[[NSString alloc] initWithBytes:&character length:4 encoding:NSUTF32LittleEndianStringEncoding]];
          continue;
        }
        if (names[name]) {
          [out appendString:names[name]];
          continue;
        }
      }
      [out appendString:@"&"];
      scanner.scanLocation = at;
    }
    text = out;
  }
  NSMutableArray *words = [NSMutableArray new];
  for (NSString *word in [text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])
    if (word.length) [words addObject:word];
  return words.count ? [words componentsJoinedByString:@" "] : nil;
}

// name="value", name='value' and name=value of one tag, the names in small letters.
static NSDictionary *attributes(NSString *tag) {
  static NSRegularExpression *pattern;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    pattern = [NSRegularExpression regularExpressionWithPattern:@"([a-zA-Z:_-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))"
                                                        options:0
                                                          error:NULL];
  });
  NSMutableDictionary *found = [NSMutableDictionary new];
  for (NSTextCheckingResult *match in [pattern matchesInString:tag options:0 range:NSMakeRange(0, tag.length)]) {
    NSString *name = [tag substringWithRange:[match rangeAtIndex:1]].lowercaseString;
    for (NSUInteger i = 2; i < 5; i++) {
      NSRange range = [match rangeAtIndex:i];
      if (range.location != NSNotFound && !found[name]) found[name] = [tag substringWithRange:range];
    }
  }
  return found;
}

ApxLinkPage *ApxLinkRead(NSString *html, NSURL *base) {
  ApxLinkPage *page = [ApxLinkPage new];
  NSMutableDictionary *meta = [NSMutableDictionary new];
  NSString *title, *icon;
  NSInteger iconRank = 0;
  static NSRegularExpression *tags;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    // A comment or a script's text could have tags in it.
    tags = [NSRegularExpression
        regularExpressionWithPattern:@"<!--.*?-->|<script\\b.*?</script\\s*>|<style\\b.*?</style\\s*>|<title\\b[^>]*>(.*?)</title\\s*>|"
                                     @"<(meta|link|base)\\b((?:\"[^\"]*\"|'[^']*'|[^>\"'])*)>"
                             options:NSRegularExpressionCaseInsensitive | NSRegularExpressionDotMatchesLineSeparators
                               error:NULL];
  });
  for (NSTextCheckingResult *match in [tags matchesInString:html options:0 range:NSMakeRange(0, html.length)]) {
    if ([match rangeAtIndex:1].location != NSNotFound) {
      if (!title) title = unescaped([html substringWithRange:[match rangeAtIndex:1]]);
      continue;
    }
    if ([match rangeAtIndex:2].location == NSNotFound) continue;
    NSString *kind = [html substringWithRange:[match rangeAtIndex:2]].lowercaseString;
    NSDictionary *has = attributes([html substringWithRange:[match rangeAtIndex:3]]);
    if ([kind isEqual:@"meta"]) {
      NSString *name = [has[@"property"] ?: has[@"name"] lowercaseString], *content = unescaped(has[@"content"]);
      if (name && content && !meta[name]) meta[name] = content;
    } else if ([kind isEqual:@"base"]) {
      NSURL *url = has[@"href"] ? [NSURL URLWithString:has[@"href"] relativeToURL:base] : nil;
      if (url) base = url;
    } else if (has[@"href"]) {
      // The picture for a home screen is bigger than the one for a tab.
      NSArray *rel = [[has[@"rel"] lowercaseString] componentsSeparatedByString:@" "];
      NSInteger rank = [rel containsObject:@"apple-touch-icon"] || [rel containsObject:@"apple-touch-icon-precomposed"] ? 2
                       : [rel containsObject:@"icon"]                                                                  ? 1
                                                                                                                       : 0;
      // SVG pictures are not drawn here.
      if ([has[@"type"] containsString:@"svg"] || [[has[@"href"] pathExtension] isEqual:@"svg"]) rank = 0;
      if (rank > iconRank) {
        iconRank = rank;
        icon = unescaped(has[@"href"]);
      }
    }
  }
  NSURL * (^url)(NSString *) = ^NSURL *(NSString *text) {
    return text ? [NSURL URLWithString:text relativeToURL:base].absoluteURL : nil;
  };
  page.title = meta[@"og:title"] ?: meta[@"twitter:title"] ?: title;
  page.image = url(meta[@"og:image:secure_url"] ?: meta[@"og:image:url"] ?: meta[@"og:image"] ?: meta[@"twitter:image"] ?: meta[@"twitter:image:src"]);
  page.video = url(meta[@"og:video:secure_url"] ?: meta[@"og:video:url"] ?: meta[@"og:video"]);
  page.icon = url(icon) ?: url(@"/favicon.ico");
  return page;
}

@implementation ApxLinkPage
@end

// ---- The provider ----

@implementation LPMetadataProvider {
  NSURLSession *_session;
  void (^_done)(LPLinkMetadata *, NSError *);
  BOOL _used;
}

- (instancetype)init {
  if (!(self = [super init])) return nil;
  _shouldFetchSubresources = YES;
  _timeout = 30;
  return self;
}

- (void)startFetchingMetadataForURL:(NSURL *)url completionHandler:(void (^)(LPLinkMetadata *, NSError *))completion {
  [self startFetchingMetadataForRequest:[NSURLRequest requestWithURL:url] completionHandler:completion];
}

- (void)startFetchingMetadataForRequest:(NSURLRequest *)request completionHandler:(void (^)(LPLinkMetadata *, NSError *))completion {
  @synchronized(self) {
    if (_used)
      [NSException raise:NSInternalInconsistencyException
                  format:@"Trying to start fetching on an LPMetadataProvider that has already started. LPMetadataProvider is a one-shot object."];
    _used = YES;
    _done = [completion copy];
  }
  LPLinkMetadata *metadata = [LPLinkMetadata new];
  metadata.originalURL = metadata.URL = request.URL;
  if (request.URL.fileURL) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      [self _apxFile:metadata];
    });
    return;
  }
  NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  configuration.timeoutIntervalForResource = _timeout;
  _session = [NSURLSession sessionWithConfiguration:configuration];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(_timeout * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
    [self _apxEnd:nil error:failure(LPErrorMetadataFetchTimedOut, nil)];
  });
  [[_session dataTaskWithRequest:request
               completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                 [self _apxTook:data response:response error:error into:metadata];
               }] resume];
}

- (void)cancel {
  [self _apxEnd:nil error:failure(LPErrorMetadataFetchCancelled, nil)];
}

// The first caller has the handler: an answer, the time limit or cancel.
- (void)_apxEnd:(LPLinkMetadata *)metadata error:(NSError *)error {
  void (^done)(LPLinkMetadata *, NSError *);
  NSURLSession *session;
  @synchronized(self) {
    done = _done;
    session = _session;
    _done = nil;
    _session = nil;
  }
  [session invalidateAndCancel];
  if (done)
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
      done(metadata, error);
    });
}

- (void)_apxFile:(LPLinkMetadata *)metadata {
  NSURL *url = metadata.URL;
  if (![NSFileManager.defaultManager fileExistsAtPath:url.path]) {
    [self _apxEnd:nil error:failure(LPErrorMetadataFetchFailed, nil)];
    return;
  }
  metadata.title = url.lastPathComponent;
  UTType *type = [UTType typeWithFilenameExtension:url.pathExtension];
  if (_shouldFetchSubresources && [type conformsToType:UTTypeImage]) metadata.imageProvider = [[NSItemProvider alloc] initWithContentsOfURL:url];
  [self _apxEnd:metadata error:nil];
}

- (void)_apxTook:(NSData *)data response:(NSURLResponse *)response error:(NSError *)error into:(LPLinkMetadata *)metadata {
  NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 200;
  if (error || status >= 400) {
    [self _apxEnd:nil error:failure(error.code == NSURLErrorTimedOut ? LPErrorMetadataFetchTimedOut : LPErrorMetadataFetchFailed, error)];
    return;
  }
  metadata.URL = response.URL ?: metadata.URL;
  NSString *mime = response.MIMEType.lowercaseString;
  if ([mime hasPrefix:@"image/"]) {
    metadata.title = metadata.URL.lastPathComponent;
    metadata.imageProvider = ApxLinkProvider(data, [UTType typeWithMIMEType:mime].identifier ?: @"public.image");
    [self _apxEnd:metadata error:nil];
    return;
  }
  if (mime && ![mime containsString:@"html"] && ![mime containsString:@"xml"]) {
    metadata.title = response.suggestedFilename ?: metadata.URL.lastPathComponent;
    [self _apxEnd:metadata error:nil];
    return;
  }
  NSString *html = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
  ApxLinkPage *page = ApxLinkRead(html ?: @"", metadata.URL);
  metadata.title = page.title;
  metadata.remoteVideoURL = page.video;
  if (!_shouldFetchSubresources) {
    [self _apxEnd:metadata error:nil];
    return;
  }
  dispatch_group_t group = dispatch_group_create();
  [self _apxPicture:page.image group:group
               into:^(NSItemProvider *provider) {
                 metadata.imageProvider = provider;
               }];
  [self _apxPicture:page.icon group:group
               into:^(NSItemProvider *provider) {
                 metadata.iconProvider = provider;
               }];
  dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
    [self _apxEnd:metadata error:nil];
  });
}

// One that cannot be had is left out: every property is optional.
- (void)_apxPicture:(NSURL *)url group:(dispatch_group_t)group into:(void (^)(NSItemProvider *))take {
  NSURLSession *session;
  @synchronized(self) {
    session = _session;
  }
  if (!url || !session) return;
  dispatch_group_enter(group);
  [[session dataTaskWithURL:url
          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? [(NSHTTPURLResponse *)response statusCode] : 200;
            if (!error && status < 400 && data.length && [UIImage imageWithData:data])
              take(ApxLinkProvider(data, [UTType typeWithMIMEType:response.MIMEType ?: @""].identifier ?: @"public.image"));
            dispatch_group_leave(group);
          }] resume];
}
@end
