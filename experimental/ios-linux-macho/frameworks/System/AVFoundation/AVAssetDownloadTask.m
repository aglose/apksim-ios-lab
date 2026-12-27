// The classes of stream downloads, so that code which asks a task for its class finds them.
#import "../../Foundation/Foundation_Private.h"
#import <AVFoundation/AVFoundation.h>

@implementation AVAssetDownloadTask
@end
@implementation AVAggregateAssetDownloadTask
@end
@implementation AVAssetDownloadURLSession
+ (AVAssetDownloadURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
                                  assetDownloadDelegate:(id<AVAssetDownloadDelegate>)delegate
                                          delegateQueue:(NSOperationQueue *)delegateQueue {
  APXGap(self, _cmd, "downloads of streams");
  return nil;
}
- (AVAssetDownloadTask *)assetDownloadTaskWithURLAsset:(AVURLAsset *)URLAsset
                                            assetTitle:(NSString *)title
                                      assetArtworkData:(NSData *)artworkData
                                               options:(NSDictionary<NSString *, id> *)options {
  return nil;
}
@end
