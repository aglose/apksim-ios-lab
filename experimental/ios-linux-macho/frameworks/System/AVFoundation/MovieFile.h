// A film or a sound that is written: a QuickTime or MPEG-4 file (ISO/IEC 14496-12, and Apple's QuickTime File Format), as MediaFile.c reads them, and
// the pictures for it from the encoder that is there.
#ifndef APX_MOVIEFILE_H
#define APX_MOVIEFILE_H
#import "Film.h"
#include "H264Encoder.h"

// ---- Pictures, one after the other, to H.264 ----
@interface ApxFilmEncoder : NSObject {
 @package
  int _width, _height;
}
- (instancetype)initWithWidth:(int)width height:(int)height rate:(double)rate bits:(double)bits keys:(int)keys;  // zero: what looks fine; nil: too large
// mode: one of AVVideoScalingMode, for a picture that is not as large; nil: Resize. NULL: it is of a format that nothing here reads.
- (NSData *)encode:(CVPixelBufferRef)picture mode:(NSString *)mode key:(BOOL)key isKey:(BOOL *)isKey;
- (CMFormatDescriptionRef)format;  // borrowed
@end

// ---- The file ----
@interface ApxMovieTrack : NSObject {
 @package
  // Set before the first sample.
  uint32_t _kind;  // 'vide' or 'soun'
  CMTimeScale _scale;  // 0: that of the first sample, or a multiple
  CGAffineTransform _turn;
  CGSize _size;  // zero: that of the pictures
  float _volume;
  BOOL _enabled;
  int _group;
  NSString *_language, *_tag;
  NSArray<AVMetadataItem *> *_metadata;
  // What came so far.
  CMFormatDescriptionRef _format;
  uint32_t _count;
  CMTime _first, _end;  // the earliest sample, and the end of the one that is the latest
}
@end
@interface ApxMovieFile : NSObject
// error: it cannot be made; there is a file already.
- (instancetype)initWithURL:(NSURL *)url type:(AVFileType)type error:(NSError **)error;
- (NSError *)add:(ApxMovieTrack *)track sample:(CMSampleBufferRef)buffer;  // with one sample or several, in the order of decoding, in the format of the file
- (NSError *)closeFrom:(CMTime)start to:(CMTime)end scale:(CMTimeScale)scale metadata:(NSArray<AVMetadataItem *> *)items first:(BOOL)first;  // first: its description comes before the samples
- (int64_t)length;  // bytes so far
- (int64_t)tables:(NSArray<AVMetadataItem *> *)items;  // about how many the description would add now
- (void)drop;  // and the file is gone
@end
NSArray<NSArray *> *ApxMetadataForFile(NSArray<AVMetadataItem *> *items, BOOL movie);  // [name of the key, its bytes, its type] each: AVMetadata.m
CMSampleBufferRef ApxSampleOf(const void *bytes, size_t length, CMFormatDescriptionRef format, CMItemCount count, CMSampleTimingInfo time, size_t each) CF_RETURNS_RETAINED;
#endif
