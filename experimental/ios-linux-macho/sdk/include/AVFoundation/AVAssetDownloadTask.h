#ifndef APX_AVASSETDOWNLOADTASK_H
#define APX_AVASSETDOWNLOADTASK_H
#import <AVFoundation/AVAsset.h>
#import <Foundation/NSURLSession.h>
NS_ASSUME_NONNULL_BEGIN
// Downloads of HTTP Live Streams. The runner makes none.
@interface AVAssetDownloadTask : NSURLSessionTask
@property(nonatomic, readonly) AVURLAsset *URLAsset;
@property(nonatomic, readonly) NSDictionary<NSString *, id> *options;
@end
@interface AVAggregateAssetDownloadTask : NSURLSessionTask
@property(nonatomic, readonly) AVURLAsset *URLAsset;
@end
@protocol AVAssetDownloadDelegate <NSURLSessionTaskDelegate>
@optional
- (void)URLSession:(NSURLSession *)session assetDownloadTask:(AVAssetDownloadTask *)assetDownloadTask didFinishDownloadingToURL:(NSURL *)location;
@end
@interface AVAssetDownloadURLSession : NSURLSession
+ (AVAssetDownloadURLSession *)sessionWithConfiguration:(NSURLSessionConfiguration *)configuration
                                  assetDownloadDelegate:(id<AVAssetDownloadDelegate>)delegate
                                          delegateQueue:(NSOperationQueue *)delegateQueue;
- (AVAssetDownloadTask *)assetDownloadTaskWithURLAsset:(AVURLAsset *)URLAsset
                                            assetTitle:(NSString *)title
                                      assetArtworkData:(NSData *)artworkData
                                               options:(NSDictionary<NSString *, id> *)options;
@end
NS_ASSUME_NONNULL_END
#endif
