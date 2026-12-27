// What a PDF that an app writes has beside the pages that cairo draws: boxes, links, places to link to, an outline, metadata and passwords. The
// file is read again and its objects written anew, as nothing of that is known to cairo or before the end. APX_NO_ARC
#import "CGPDFInternal.h"
#include <CommonCrypto/CommonDigest.h>
#include <math.h>

typedef struct { NSMutableData *to; const PDFLock *lock; int number; } Out;
static void say(Out *o, NSString *s) { [o->to appendData:[s dataUsingEncoding:NSISOLatin1StringEncoding]]; }
#define SAY(...) say(o, [NSString stringWithFormat:__VA_ARGS__])
static void bytes(Out *o, const uint8_t *p, size_t n) {
  NSData *d = o->lock ? ApxPDFLocked(o->lock, p, n, o->number) : [NSData dataWithBytes:p length:n];
  p = [d bytes];
  NSMutableString *s = [NSMutableString stringWithCapacity:n * 2 + 2];
  for (size_t i = 0; i < n; i++) [s appendFormat:@"%02X", p[i]];
  SAY(@"<%@>", s);
}
static void words(Out *o, NSString *s) {  // plain ones as they are, others in UTF-16 (7.9.2.2)
  NSData *d = [s dataUsingEncoding:NSASCIIStringEncoding];
  if (!d) {
    NSMutableData *wide = [NSMutableData dataWithBytes:"\xFE\xFF" length:2];
    [wide appendData:[s dataUsingEncoding:NSUTF16BigEndianStringEncoding]];
    d = wide;
  }
  bytes(o, [d bytes], [d length]);
}
static void name(Out *o, const char *s) {
  NSMutableString *t = [NSMutableString stringWithString:@"/"];
  for (; *s; s++) {
    uint8_t c = (uint8_t)*s;
    if (c <= 32 || c >= 127 || c == '#' || ApxPDFIsDelimiter(c)) [t appendFormat:@"#%02X", c];
    else [t appendFormat:@"%c", c];
  }
  say(o, t);
}
static NSString *number(double v) { return v == rint(v) && fabs(v) < 1e9 ? [NSString stringWithFormat:@"%lld", (long long)v] : [NSString stringWithFormat:@"%.5f", v]; }
static void rect(Out *o, CGRect r) { SAY(@"[%@ %@ %@ %@]", number(CGRectGetMinX(r)), number(CGRectGetMinY(r)), number(CGRectGetMaxX(r)), number(CGRectGetMaxY(r))); }
static void object(Out *o, const PDFObject *x, int depth);
static void entries(Out *o, PDFDict *d, int depth, NSSet *without) {
  for (size_t i = 0; i < d->count; i++) {
    if ([without containsObject:[NSString stringWithUTF8String:d->keys[i]] ?: @""]) continue;
    name(o, d->keys[i]);
    say(o, @" ");
    object(o, &d->at[i], depth + 1);
    say(o, @"\n");
  }
}
static void object(Out *o, const PDFObject *x, int depth) {
  if (depth > 60) { say(o, @"null"); return; }
  switch (x->type) {
    case kCGPDFObjectTypeBoolean: say(o, x->b ? @"true" : @"false"); break;
    case kCGPDFObjectTypeInteger: SAY(@"%lld", (long long)x->i); break;
    case kCGPDFObjectTypeReal: say(o, number(x->r)); break;
    case kCGPDFObjectTypeName: name(o, x->name); break;
    case kCGPDFObjectTypeString: bytes(o, x->string->bytes, x->string->length); break;
    case kCGPDFObjectTypeArray:
      say(o, @"[");
      for (size_t i = 0; i < x->array->count; i++) { if (i) say(o, @" "); object(o, &x->array->at[i], depth + 1); }
      say(o, @"]");
      break;
    case kCGPDFObjectTypeDictionary:
      say(o, @"<<\n");
      entries(o, x->dict, depth, nil);
      say(o, @">>");
      break;
    case PDF_REF: SAY(@"%d 0 R", x->ref.number); break;
    default: say(o, @"null");
  }
}
static void stream(Out *o, const uint8_t *p, size_t n) {
  NSData *d = o->lock ? ApxPDFLocked(o->lock, p, n, o->number) : [NSData dataWithBytesNoCopy:(void *)p length:n freeWhenDone:NO];
  SAY(@"/Length %zu >>\nstream\n", (size_t)[d length]);
  [o->to appendData:d];
  say(o, @"\nendstream");
}

// The lines of an outline (12.3.3), each an object: the numbers of the first and last, and how many there are.
typedef struct { int first, last, count; } Lines;
static const CGRect *rect_in(id data) { return [data isKindOfClass:[NSData class]] && [data length] == sizeof(CGRect) ? [data bytes] : NULL; }
static Lines outline(NSArray *children, int parent, int *next, int depth, void (^add)(int, void (^)(Out *)), int (^page)(int), CGPoint (^origin)(int)) {
  Lines all = {0, 0, 0};
  NSMutableArray *kept = [NSMutableArray array];
  for (id c in [children isKindOfClass:[NSArray class]] && depth < 32 ? children : nil) if ([c isKindOfClass:[NSDictionary class]]) [kept addObject:c];
  all.first = *next;
  *next += (int)[kept count];
  all.last = *next - 1;
  all.count = (int)[kept count];
  for (int i = 0; i < all.count; i++) {
    NSDictionary *c = [kept objectAtIndex:(NSUInteger)i];
    int own = all.first + i;
    Lines in = outline([c objectForKey:(id)kCGPDFOutlineChildren], own, next, depth + 1, add, page, origin);
    add(own, ^(Out *o) {
      say(o, @"<< /Title ");
      id title = [c objectForKey:(id)kCGPDFOutlineTitle], to = [c objectForKey:(id)kCGPDFOutlineDestination];
      words(o, [title isKindOfClass:[NSString class]] ? title : @"");
      SAY(@" /Parent %d 0 R", parent);
      if (i) SAY(@" /Prev %d 0 R", own - 1);
      if (i + 1 < all.count) SAY(@" /Next %d 0 R", own + 1);
      if (in.count) SAY(@" /First %d 0 R /Last %d 0 R /Count %d", in.first, in.last, in.count);
      if ([to isKindOfClass:[NSURL class]]) {
        say(o, @" /A << /S /URI /URI ");
        words(o, [to absoluteString]);
        say(o, @" >>");
      } else if ([to isKindOfClass:[NSNumber class]] && page([to intValue])) {
        const CGRect *r = rect_in([c objectForKey:(id)kCGPDFOutlineDestinationRect]);
        CGPoint p = origin([to intValue]);
        if (r) { SAY(@" /Dest [%d 0 R /FitR %@ %@ %@ %@]", page([to intValue]), number(CGRectGetMinX(*r) - p.x), number(CGRectGetMinY(*r) - p.y), number(CGRectGetMaxX(*r) - p.x), number(CGRectGetMaxY(*r) - p.y)); }
        else SAY(@" /Dest [%d 0 R /Fit]", page([to intValue]));
      }
      say(o, @" >>");
    });
  }
  return all;
}

// `pages`: for each a dictionary with "origin" (of its media box, which cairo has at 0, 0), "boxes" by their names in the file, "links", each with
// "rect" and "url" or "name", and "places": points by name. `whole`: "outline", "metadata", "info": lists of words by name, and "owner", "user",
// "bits", "permissions". Rectangles and points are NSData.
NSData *ApxPDFFinished(NSData *file, NSArray *pages, NSDictionary *whole) {
  CGDataProviderRef from = CGDataProviderCreateWithCFData((CFDataRef)file);
  CGPDFDocumentRef made = CGPDFDocumentCreateWithProvider(from);
  CGDataProviderRelease(from);
  ApxCGPDFDocument *d = (ApxCGPDFDocument *)made;
  // Of cairo there can be one more, for what is drawn after the last page or if there is none
  if (!d || CGPDFDocumentGetNumberOfPages(made) < [pages count]) {
    apx_gap("CGPDFContextClose: a file that cannot be read again, so it lacks what the app has said beside the pages");
    CGPDFDocumentRelease(made);
    return [whole objectForKey:@"owner"] ? nil : file;  // never one without the password that it is to have
  }
  uint8_t digest[16];
  CC_MD5([file bytes], (CC_LONG)[file length], digest);
  PDFLock lock = {0};
  NSString *owner = [whole objectForKey:@"owner"];
  if (owner) {
    lock.length = [[whole objectForKey:@"bits"] intValue] / 8;
    lock.permissions = [[whole objectForKey:@"permissions"] intValue];
    ApxPDFLockMake(&lock, [[whole objectForKey:@"user"] ?: @"" UTF8String], [owner UTF8String], digest);
  }
  NSMutableData *out = [NSMutableData dataWithBytes:"%PDF-1.5\n%\xE2\xE3\xCF\xD3\n" length:15];
  NSMutableArray *places = [NSMutableArray array];  // [number, where it begins]
  int count = (int)d->count;
  __block int next = count;
  const PDFLock *key = owner ? &lock : NULL;
  // Writes object n
  void (^add)(int, void (^)(Out *)) = ^(int n, void (^write)(Out *)) {
    Out x = {out, key, n}, *o = &x;
    [places addObject:[NSArray arrayWithObjects:[NSNumber numberWithInt:n], [NSNumber numberWithUnsignedInteger:[out length]], nil]];
    SAY(@"%d 0 obj\n", n);
    write(o);
    say(o, @"\nendobj\n");
  };
  int *at = calloc([pages count] + 1, sizeof *at), root = 0;
  const PDFObject *catalog = NULL;
  for (size_t i = 0; i < d->trailer->count; i++) if (!strcmp(d->trailer->keys[i], "Root") && d->trailer->at[i].type == PDF_REF) root = d->trailer->at[i].ref.number;
  int (^page)(int) = ^(int n) { return n > 0 && n <= (int)[pages count] ? at[n - 1] : 0; };
  CGPoint (^origin)(int) = ^(int n) { CGPoint p; [[[pages objectAtIndex:(NSUInteger)n - 1] objectForKey:@"origin"] getBytes:&p length:sizeof p]; return p; };
  const PDFObject **all = calloc((size_t)count + 1, sizeof *all);
  for (int n = 1; n < count; n++) {
    if (!d->places[n].kind) continue;
    PDFObject ref = {.type = PDF_REF, .ref = {n, d->places[n].kind == 1 ? d->places[n].generation : 0}};
    all[n] = ApxPDFFollow(d, &ref);
    if (n == root) catalog = all[n];
    for (size_t i = 0; i < [pages count]; i++) if (all[n]->type == kCGPDFObjectTypeDictionary && all[n]->dict == ((ApxCGPDFPage *)CGPDFDocumentGetPage(made, i + 1))->dict) at[i] = n;
  }
  // What is new comes first, for the catalog and the pages name it
  NSMutableDictionary *links = [NSMutableDictionary dictionary], *named = [NSMutableDictionary dictionary];
  for (size_t i = 0; i < [pages count]; i++) {
    NSDictionary *p = [pages objectAtIndex:i];
    CGPoint o0 = origin((int)i + 1);
    NSMutableArray *mine = [NSMutableArray array];
    for (NSDictionary *l in [p objectForKey:@"links"]) {
      int n = next++;
      [mine addObject:[NSNumber numberWithInt:n]];
      CGRect r = CGRectOffset(*rect_in([l objectForKey:@"rect"]), -o0.x, -o0.y);
      add(n, ^(Out *o) {
        say(o, @"<< /Type /Annot /Subtype /Link /Border [0 0 0] /Rect ");
        rect(o, r);
        if ([l objectForKey:@"url"]) { say(o, @" /A << /S /URI /URI "); words(o, [l objectForKey:@"url"]); say(o, @" >>"); }
        else { say(o, @" /Dest "); words(o, [l objectForKey:@"name"]); }
        say(o, @" >>");
      });
    }
    if ([mine count]) [links setObject:mine forKey:[NSNumber numberWithInt:at[i]]];
    NSDictionary *points = [p objectForKey:@"places"];
    for (NSString *n in points) {
      CGPoint q;
      [[points objectForKey:n] getBytes:&q length:sizeof q];
      [named setObject:[NSString stringWithFormat:@"[%d 0 R /XYZ %@ %@ null]", at[i], number(q.x - o0.x), number(q.y - o0.y)] forKey:n];
    }
  }
  int names = 0, lines = 0, metadata = 0;
  if ([named count]) {  // a tree of names of one node, sorted by their bytes (7.9.6)
    names = next++;
    add(names, ^(Out *o) {
      say(o, @"<< /Names [\n");
      for (NSString *n in [[named allKeys] sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        // One that is not ASCII is written as UTF-16 with a mark, 0xFE, before it
        bool first = [a canBeConvertedToEncoding:NSASCIIStringEncoding], second = [b canBeConvertedToEncoding:NSASCIIStringEncoding];
        return first != second ? (first ? NSOrderedAscending : NSOrderedDescending) : [a compare:b options:NSLiteralSearch];
      }]) { words(o, n); SAY(@" %@\n", [named objectForKey:n]); }
      say(o, @"] >>");
    });
  }
  NSDictionary *top = [whole objectForKey:@"outline"];
  if (top) {
    lines = next++;
    Lines in = outline([top objectForKey:(id)kCGPDFOutlineChildren], lines, &next, 0, add, page, origin);
    if (in.count) add(lines, ^(Out *o) { SAY(@"<< /Type /Outlines /First %d 0 R /Last %d 0 R /Count %d >>", in.first, in.last, in.count); });
    else lines = 0;
  }
  NSData *xml = [whole objectForKey:@"metadata"];
  if (xml) {
    metadata = next++;
    add(metadata, ^(Out *o) { say(o, @"<< /Type /Metadata /Subtype /XML "); stream(o, [xml bytes], [xml length]); });
  }
  PDFDict *info = ApxPDFDictOf(ApxPDFGet(d->trailer, "Info"));
  NSDictionary *said = [whole objectForKey:@"info"];
  for (int n = 1; n < count; n++) {
    const PDFObject *x = all[n];
    if (!x) continue;
    PDFDict *dict = ApxPDFDictOf(x);
    NSArray *mine = [links objectForKey:[NSNumber numberWithInt:n]];
    int which = -1;
    for (size_t i = 0; i < [pages count]; i++) if (at[i] == n) which = (int)i;
    add(n, ^(Out *o) {
      if (!dict) { object(o, x, 0); return; }
      say(o, @"<<\n");
      PDFStream *s = ApxPDFStreamOf(x);
      NSMutableSet *without = [NSMutableSet setWithArray:dict == info ? [said allKeys] : [NSArray array]];
      if (s) [without addObject:@"Length"];
      if (n == root && !owner) [without addObject:@"Version"];
      entries(o, dict, 0, without);
      if (which >= 0) {
        NSDictionary *boxes = [[pages objectAtIndex:(NSUInteger)which] objectForKey:@"boxes"];
        CGPoint p = origin(which + 1);
        for (NSString *b in boxes) { SAY(@"/%@ ", b); rect(o, CGRectOffset(*rect_in([boxes objectForKey:b]), -p.x, -p.y)); say(o, @"\n"); }
        if (mine) { say(o, @"/Annots ["); for (NSNumber *l in mine) SAY(@"%@ 0 R ", l); say(o, @"]\n"); }
      }
      if (dict == info) for (NSString *k in said) {
        SAY(@"/%@ [", k);
        for (NSString *w in [said objectForKey:k]) words(o, w);
        say(o, @"]\n");
      }
      if (x == catalog) {
        if (names) SAY(@"/Names << /Dests %d 0 R >>\n", names);
        if (lines) SAY(@"/Outlines %d 0 R\n", lines);
        if (metadata) SAY(@"/Metadata %d 0 R\n", metadata);
      }
      if (s) stream(o, s->raw, s->length);
      else say(o, @">>");
    });
  }
  int encrypt = 0;
  if (owner) {
    encrypt = next++;
    add(encrypt, ^(Out *o) {
      o->lock = NULL;  // it says how the others are
      SAY(@"<< /Filter /Standard /V 2 /R 3 /Length %d /P %d /O ", lock.length * 8, lock.permissions);
      bytes(o, lock.owner, 32);
      say(o, @" /U ");
      bytes(o, lock.user, 32);
      say(o, @" >>");
    });
  }
  size_t table = [out length];
  int64_t *where = calloc((size_t)next, sizeof *where);
  for (NSArray *p in places) where[[[p objectAtIndex:0] intValue]] = [[p objectAtIndex:1] longLongValue];
  Out x = {out, NULL, 0}, *o = &x;
  SAY(@"xref\n0 %d\n", next);
  for (int n = 0; n < next; n++) say(o, where[n] ? [NSString stringWithFormat:@"%010lld 00000 n \n", where[n]] : @"0000000000 65535 f \n");
  SAY(@"trailer\n<< /Size %d /Root %d 0 R ", next, root);
  for (size_t i = 0; i < d->trailer->count; i++) if (!strcmp(d->trailer->keys[i], "Info") && d->trailer->at[i].type == PDF_REF) SAY(@"/Info %d 0 R ", d->trailer->at[i].ref.number);
  if (encrypt) SAY(@"/Encrypt %d 0 R ", encrypt);
  say(o, @"/ID [");
  bytes(o, digest, 16);
  bytes(o, digest, 16);
  SAY(@"] >>\nstartxref\n%zu\n%%%%EOF\n", table);
  free(where);
  free(all);
  free(at);
  CGPDFDocumentRelease(made);
  return out;
}
