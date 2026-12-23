// The CFURL and CFPropertyList functions, over NSURL and NSPropertyListSerialization.
#import "Net_Private.h"
#import <CoreFoundation/CFPropertyList.h>
#import <CoreFoundation/CFURL.h>

#define U(ref) ((__bridge NSURL *)(ref))
#define S(ref) ((__bridge NSString *)(ref))
#define KEEP(object) CFBridgingRetain(object)

CFURLRef CFURLCreateWithString(CFAllocatorRef a, CFStringRef s, CFURLRef base) {
  return s && S(s).length ? KEEP([NSURL URLWithString:S(s) relativeToURL:U(base)]) : NULL;
}
CFURLRef CFURLCreateWithBytes(CFAllocatorRef a, const UInt8 *bytes, CFIndex n, CFStringEncoding encoding, CFURLRef base) {
  NSString *s = [[NSString alloc] initWithBytes:bytes length:n encoding:CFStringConvertEncodingToNSStringEncoding(encoding)];
  return s.length ? KEEP([NSURL URLWithString:s relativeToURL:U(base)]) : NULL;
}
CFURLRef CFURLCreateWithFileSystemPath(CFAllocatorRef a, CFStringRef path, CFURLPathStyle style, Boolean dir) {
  return path ? KEEP([NSURL fileURLWithPath:S(path) isDirectory:dir]) : NULL;
}
CFURLRef CFURLCreateFromFileSystemRepresentation(CFAllocatorRef a, const UInt8 *buffer, CFIndex n, Boolean dir) {
  NSString *path = [[NSString alloc] initWithBytes:buffer length:n encoding:NSUTF8StringEncoding];
  return path ? KEEP([NSURL fileURLWithPath:path isDirectory:dir]) : NULL;
}
Boolean CFURLGetFileSystemRepresentation(CFURLRef url, Boolean resolve, UInt8 *buffer, CFIndex max) {
  const char *p = (resolve ? U(url).path : U(url).relativePath).UTF8String;
  if (!p || (CFIndex)strlen(p) >= max) return false;
  strcpy((char *)buffer, p);
  return true;
}
CFURLRef CFURLCopyAbsoluteURL(CFURLRef url) { return KEEP(U(url).absoluteURL); }
CFStringRef CFURLGetString(CFURLRef url) { return (__bridge CFStringRef)U(url).relativeString; }  // the url's own string
CFStringRef CFURLCopyScheme(CFURLRef url) { return KEEP(U(url).scheme); }
CFStringRef CFURLCopyHostName(CFURLRef url) { return KEEP(U(url).host); }
CFStringRef CFURLCopyPath(CFURLRef url) {  // still percent-encoded
  NSURLComponents *c = [NSURLComponents componentsWithURL:U(url) resolvingAgainstBaseURL:NO];
  return KEEP(c.percentEncodedPath);
}
static NSURLComponents *parts(CFURLRef url) { return [NSURLComponents componentsWithURL:U(url) resolvingAgainstBaseURL:NO]; }
CFStringRef CFURLCopyNetLocation(CFURLRef url) {  // user:password@host:port
  NSURLComponents *c = parts(url);
  if (!c.percentEncodedHost) return NULL;
  NSString *user = !c.percentEncodedUser ? @"" : c.percentEncodedPassword ? [NSString stringWithFormat:@"%@:%@@", c.percentEncodedUser, c.percentEncodedPassword]
                                                                          : [c.percentEncodedUser stringByAppendingString:@"@"];
  return KEEP(([NSString stringWithFormat:@"%@%@%@", user, c.percentEncodedHost, c.port ? [NSString stringWithFormat:@":%@", c.port] : @""]));
}
CFStringRef CFURLCopyResourceSpecifier(CFURLRef url) {  // what comes after the path
  NSURLComponents *c = parts(url);
  NSString *s = [NSString stringWithFormat:@"%@%@%@%@", c.percentEncodedQuery ? @"?" : @"", c.percentEncodedQuery ?: @"", c.percentEncodedFragment ? @"#" : @"", c.percentEncodedFragment ?: @""];
  return s.length ? KEEP(s) : NULL;
}
CFStringRef CFURLCopyUserName(CFURLRef url) { return KEEP(U(url).user); }
CFStringRef CFURLCopyPassword(CFURLRef url) { return KEEP(U(url).password); }
static CFStringRef unescaped(NSString *s, CFStringRef leave) {  // leave NULL: as it is
  return !s ? NULL : leave ? CFURLCreateStringByReplacingPercentEscapes(NULL, (__bridge CFStringRef)s, leave) : KEEP(s);
}
CFStringRef CFURLCopyQueryString(CFURLRef url, CFStringRef leave) { return unescaped(parts(url).percentEncodedQuery, leave); }
CFStringRef CFURLCopyFragment(CFURLRef url, CFStringRef leave) { return unescaped(parts(url).percentEncodedFragment, leave); }
CFURLRef CFURLGetBaseURL(CFURLRef url) { return (__bridge CFURLRef)U(url).baseURL; }
SInt32 CFURLGetPortNumber(CFURLRef url) { return U(url).port ? U(url).port.intValue : -1; }
Boolean CFURLCanBeDecomposed(CFURLRef url) { return !U(url).scheme || [U(url).resourceSpecifier hasPrefix:@"/"]; }
Boolean CFURLHasDirectoryPath(CFURLRef url) { return U(url).hasDirectoryPath; }
CFStringRef CFURLCopyFileSystemPath(CFURLRef url, CFURLPathStyle style) { return KEEP(U(url).relativePath); }
CFStringRef CFURLCopyLastPathComponent(CFURLRef url) { return KEEP(U(url).lastPathComponent); }
CFStringRef CFURLCopyPathExtension(CFURLRef url) { return U(url).pathExtension.length ? KEEP(U(url).pathExtension) : NULL; }
CFURLRef CFURLCreateCopyAppendingPathComponent(CFAllocatorRef a, CFURLRef url, CFStringRef component, Boolean dir) {
  return KEEP([U(url) URLByAppendingPathComponent:S(component) isDirectory:dir]);
}
CFStringRef CFURLCreateStringByAddingPercentEscapes(CFAllocatorRef a, CFStringRef original, CFStringRef leave, CFStringRef escape,
                                                    CFStringEncoding encoding) {
  static const char digits[] = "0123456789ABCDEF";
  if (!original) return NULL;
  NSData *d = [S(original) dataUsingEncoding:CFStringConvertEncodingToNSStringEncoding(encoding)];
  if (!d) return NULL;
  const uint8_t *p = d.bytes;
  APXBytes out = {0};
  for (NSUInteger i = 0; i < d.length; i++) {
    uint8_t c = p[i];
    BOOL keep = c > 32 && c < 127 && !strchr("\"#%<>[\\]^`{|}", c);
    if (c < 128) {
      NSString *s = [NSString stringWithFormat:@"%c", c];
      if (leave && [S(leave) containsString:s]) keep = YES;
      if (escape && [S(escape) containsString:s]) keep = NO;
    }
    if (keep) { APXBytesByte(&out, c); continue; }
    APXBytesByte(&out, '%');
    APXBytesByte(&out, digits[c >> 4]);
    APXBytesByte(&out, digits[c & 15]);
  }
  return KEEP(APXBytesNSString(&out));
}

static void giveError(CFErrorRef *out, NSError *e) { if (out) *out = e ? (CFErrorRef)CFBridgingRetain(e) : NULL; }
CFDataRef CFPropertyListCreateData(CFAllocatorRef a, CFPropertyListRef plist, CFPropertyListFormat format, CFOptionFlags options,
                                   CFErrorRef *error) {
  NSError *e = nil;
  NSData *d = [NSPropertyListSerialization dataWithPropertyList:(__bridge id)plist format:format options:options error:&e];
  giveError(error, e);
  return KEEP(d);
}
CFPropertyListRef CFPropertyListCreateWithData(CFAllocatorRef a, CFDataRef data, CFOptionFlags options, CFPropertyListFormat *format,
                                               CFErrorRef *error) {
  NSError *e = nil;
  NSPropertyListFormat f = 0;
  id v = [NSPropertyListSerialization propertyListWithData:(__bridge NSData *)data options:options format:&f error:&e];
  if (format) *format = f;
  giveError(error, e);
  return KEEP(v);
}
CFStringRef CFURLCreateStringByReplacingPercentEscapesUsingEncoding(CFAllocatorRef a, CFStringRef original, CFStringRef leave, CFStringEncoding encoding) {
  if (!original) return NULL;
  if (!leave) return CFStringCreateCopy(a, original);  // all of them stay
  NSString *s = S(original);
  NSStringEncoding e = CFStringConvertEncodingToNSStringEncoding(encoding);
  NSMutableString *out = [NSMutableString string];
  for (NSUInteger i = 0; i < s.length;) {
    if ([s characterAtIndex:i] != '%') {
      NSRange next = [s rangeOfString:@"%" options:0 range:NSMakeRange(i, s.length - i)];
      NSUInteger end = next.length ? next.location : s.length;
      [out appendString:[s substringWithRange:NSMakeRange(i, end - i)]];
      i = end;
      continue;
    }
    NSMutableData *run = [NSMutableData data];  // escapes in a row, which may be one character together
    NSUInteger from = i;
    for (; i < s.length && [s characterAtIndex:i] == '%'; i += 3) {
      unichar high = i + 2 < s.length ? [s characterAtIndex:i + 1] : 0, low = i + 2 < s.length ? [s characterAtIndex:i + 2] : 0;
      if (high > 127 || low > 127 || !isxdigit(high) || !isxdigit(low)) return NULL;
      uint8_t byte = (uint8_t)((isdigit(high) ? high - '0' : (high | 32) - 'a' + 10) << 4 | (isdigit(low) ? low - '0' : (low | 32) - 'a' + 10));
      if (byte < 128 && [S(leave) rangeOfString:[NSString stringWithFormat:@"%c", byte]].length) break;
      [run appendBytes:&byte length:1];
    }
    if (i == from) {
      [out appendString:[s substringWithRange:NSMakeRange(i, 3)]];
      i += 3;
      continue;
    }
    NSString *part = [[NSString alloc] initWithData:run encoding:e];
    if (!part) return NULL;
    [out appendString:part];
  }
  return KEEP([out copy]);
}
CFStringRef CFURLCreateStringByReplacingPercentEscapes(CFAllocatorRef a, CFStringRef original, CFStringRef leave) {
  return CFURLCreateStringByReplacingPercentEscapesUsingEncoding(a, original, leave, kCFStringEncodingUTF8);
}
