#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import "Check.h"

NSURL *clip(NSString *name);    // "film.mp4" in the app's bundle
NSURL *remote(NSString *path);  // on the server of check.py
AVPlayerItem *item(NSString *name);
CMTime at(double seconds);

// Writes down what happens to the objects that it watches, in order: "status 1", "tcs 2", "rate 1", ...
@interface Diary : NSObject
@property (nonatomic, readonly) NSMutableArray<NSString *> *lines;
- (void)watch:(id)object keys:(NSArray<NSString *> *)keys;
- (void)hear:(NSNotificationName)name of:(id)object as:(NSString *)line;
- (void)stop;  // before its objects go away
- (NSUInteger)count:(NSString *)line;
@end
