// Where the bytes of a film come from. Used by one thread at a time, which it holds up until they are there; `cancel` is for any thread.
#ifndef APX_MEDIASOURCE_H
#define APX_MEDIASOURCE_H
#import <Foundation/Foundation.h>

@interface ApxMediaSource : NSObject {
 @package
  NSURL *_url;
  int64_t _length;
  NSString *_type;  // the MIME type that a server gave, or nil
  NSError *_error;  // of the read that failed
  BOOL _cancelled;
}
- (BOOL)open;  // finds out the length; NO: see _error
- (int64_t)readAt:(int64_t)at into:(void *)to length:(size_t)n;  // as ApxMediaRead
- (NSData *)whole;  // nil: see _error
- (void)cancel;
@end
ApxMediaSource *ApxMediaSourceOf(NSURL *url, NSDictionary *options);  // the options of an AVURLAsset
NSError *ApxMediaMissing(NSURL *url);  // as for a file that is not there and for a server's 404
#endif
