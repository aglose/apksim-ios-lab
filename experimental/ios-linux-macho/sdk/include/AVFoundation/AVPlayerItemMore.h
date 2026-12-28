// What an item gives an app beside its pictures: texts and metadata, and a time for layers.
#ifndef APX_AVPLAYERITEMMORE_H
#define APX_AVPLAYERITEMMORE_H
#import <AVFoundation/AVFoundation.h>
NS_ASSUME_NONNULL_BEGIN
@protocol AVPlayerItemOutputPushDelegate <NSObject>
@optional
- (void)outputSequenceWasFlushed:(AVPlayerItemOutput *)output;
@end
@class AVDateRangeMetadataGroup, AVTimedMetadataGroup, AVPlayerItemMetadataOutput, AVPlayerItemLegibleOutput, AVPlayerItemMetadataCollector;
@protocol AVPlayerItemMetadataOutputPushDelegate <AVPlayerItemOutputPushDelegate>
@optional
- (void)metadataOutput:(AVPlayerItemMetadataOutput *)output didOutputTimedMetadataGroups:(NSArray<AVTimedMetadataGroup *> *)groups fromPlayerItemTrack:(nullable AVPlayerItemTrack *)track;
@end
@interface AVPlayerItemMetadataOutput : AVPlayerItemOutput  // no track of metadata is read here, so nothing comes
- (instancetype)initWithIdentifiers:(nullable NSArray<NSString *> *)identifiers NS_DESIGNATED_INITIALIZER;
- (void)setDelegate:(nullable id<AVPlayerItemMetadataOutputPushDelegate>)delegate queue:(nullable dispatch_queue_t)delegateQueue;
@property (nonatomic, readonly, weak, nullable) id<AVPlayerItemMetadataOutputPushDelegate> delegate;
@property (nonatomic, readonly, nullable) dispatch_queue_t delegateQueue;
@property (nonatomic, readwrite) NSTimeInterval advanceIntervalForDelegateInvocation;
@end
typedef NSString *AVPlayerItemLegibleOutputTextStylingResolution NS_TYPED_ENUM NS_SWIFT_NAME(AVPlayerItemLegibleOutput.TextStylingResolution);
FOUNDATION_EXPORT AVPlayerItemLegibleOutputTextStylingResolution const AVPlayerItemLegibleOutputTextStylingResolutionDefault, AVPlayerItemLegibleOutputTextStylingResolutionSourceAndRulesOnly;
@protocol AVPlayerItemLegibleOutputPushDelegate <AVPlayerItemOutputPushDelegate>
@optional
- (void)legibleOutput:(AVPlayerItemLegibleOutput *)output didOutputAttributedStrings:(NSArray<NSAttributedString *> *)strings nativeSampleBuffers:(NSArray *)nativeSamples forItemTime:(CMTime)itemTime;
@end
@interface AVPlayerItemLegibleOutput : AVPlayerItemOutput
- (instancetype)initWithMediaSubtypesForNativeRepresentation:(NSArray<NSNumber *> *)subtypes;
- (void)setDelegate:(nullable id<AVPlayerItemLegibleOutputPushDelegate>)delegate queue:(nullable dispatch_queue_t)delegateQueue;
@property (nonatomic, readonly, weak, nullable) id<AVPlayerItemLegibleOutputPushDelegate> delegate;
@property (nonatomic, readonly, nullable) dispatch_queue_t delegateQueue;
@property (nonatomic, readwrite) NSTimeInterval advanceIntervalForDelegateInvocation;
@property (nonatomic, copy) AVPlayerItemLegibleOutputTextStylingResolution textStylingResolution;
@end
@interface AVPlayerItemMediaDataCollector : NSObject
@end
@protocol AVPlayerItemMetadataCollectorPushDelegate <NSObject>
- (void)metadataCollector:(AVPlayerItemMetadataCollector *)metadataCollector didCollectDateRangeMetadataGroups:(NSArray<AVDateRangeMetadataGroup *> *)metadataGroups
      indexesOfNewGroups:(NSIndexSet *)indexesOfNewGroups indexesOfModifiedGroups:(NSIndexSet *)indexesOfModifiedGroups;
@end
@interface AVPlayerItemMetadataCollector : AVPlayerItemMediaDataCollector  // the date ranges of a stream's playlist are not read here
- (instancetype)initWithIdentifiers:(nullable NSArray<NSString *> *)identifiers classifyingLabels:(nullable NSArray<NSString *> *)classifyingLabels;
- (void)setDelegate:(nullable id<AVPlayerItemMetadataCollectorPushDelegate>)delegate queue:(nullable dispatch_queue_t)delegateQueue;
@property (nonatomic, readonly, weak, nullable) id<AVPlayerItemMetadataCollectorPushDelegate> delegate;
@property (nonatomic, readonly, nullable) dispatch_queue_t delegateQueue;
@end
@interface AVPlayerItem (ApxCollectors)
@property (nonatomic, readonly) NSArray<AVPlayerItemMediaDataCollector *> *mediaDataCollectors;
- (void)addMediaDataCollector:(AVPlayerItemMediaDataCollector *)collector;
- (void)removeMediaDataCollector:(AVPlayerItemMediaDataCollector *)collector;
@end
@interface AVSynchronizedLayer : CALayer
+ (AVSynchronizedLayer *)synchronizedLayerWithPlayerItem:(AVPlayerItem *)playerItem;
@property (nonatomic, retain, nullable) AVPlayerItem *playerItem;
@end
NS_ASSUME_NONNULL_END
#endif
