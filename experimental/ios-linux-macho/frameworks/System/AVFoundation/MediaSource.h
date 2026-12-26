// Where the bytes of a film come from. Used by one thread at a time, which it holds up until they are there; `cancel` is for any thread.
#ifndef APX_MEDIASOURCE_H
#define APX_MEDIASOURCE_H
#import <AVFoundation/AVFoundation.h>

@interface ApxMediaSource : NSObject {
 @package
  NSURL *_url, *_final;  // _final: where a server has sent us, or nil
  int64_t _length;
  int64_t _most;    // set before `open`: what is longer is refused, whatever a server says of it; 0: all that comes
  NSString *_type;  // the MIME type that a server gave, or nil
  NSError *_error;  // of the read that failed
  BOOL _cancelled;
  BOOL _live;       // a sound without an end; there is nothing to read
  int _requests, _status;  // for the logs of an item
  int64_t _transferred;
}
- (BOOL)open;  // finds out the length; NO: see _error
- (int64_t)readAt:(int64_t)at into:(void *)to length:(size_t)n;  // as ApxMediaRead
- (NSData *)whole;  // nil: see _error
- (void)cancel;
- (void)close;  // no more reads; what was read is given back
@end
ApxMediaSource *ApxMediaSourceOf(NSURL *url, NSDictionary *options, AVAssetResourceLoader *loader);  // the options of an AVURLAsset, which may have a loader
BOOL ApxMediaAsksLoader(NSURL *url, AVAssetResourceLoader *loader);  // whether the app itself delivers it
NSError *ApxMediaMissing(NSURL *url);  // as for a file that is not there and for a server's 404
#endif
