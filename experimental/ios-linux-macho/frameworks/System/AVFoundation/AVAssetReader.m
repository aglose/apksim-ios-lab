// The samples of a film for the app itself: as they are in the file, or decoded by the plugin "video". Edit lists are applied: what lies before the
// film's beginning, as the first samples of AAC do, is left out.
#import "Film.h"
#import "AudioFile_Private.h"

static NSError *noDecoder(void) { return ApxMediaError(AVErrorDecoderNotFound, @"Cannot Decode", @"The decoder required for this media cannot be found."); }
static NSError *undecodable(void) { return ApxMediaError(AVErrorDecodeFailed, @"Cannot Decode", @"The media data could not be decoded. It may be damaged."); }

// ---- Sound as floats, channel by channel for each frame ----
@interface ApxSoundReader : NSObject {
 @package
  NSError *_error;
  double _rate;       // of what `next` gave last
  int _channels;
  double _time;       // when it begins, in seconds of the film
}
- (instancetype)initWithSamples:(ApxTrackSamples *)file from:(double)start;  // opened
- (NSData *)next;  // nil: the end, or _error
@end
@implementation ApxSoundReader {
  ApxTrackSamples *_file;
  const ApxMediaDecoder *_table;
  ApxDecoder *_decoder;
  uint32_t _next, _end;
  BOOL _drained;
}
- (instancetype)initWithSamples:(ApxTrackSamples *)file from:(double)start {
  if (!(self = [super init])) return nil;
  _file = file;
  const ApxMediaTrack *t = file->_t;
  uint32_t rank = [file rankAt:start];
  _end = file->_samples->count;
  if (ApxAudioFormatOf(t) == kAudioFormatLinearPCM) {
    _next = rank;
    return self;
  }
  _next = rank > 2 ? rank - 2 : 0;  // a packet needs the one before it; two for MP3, whose bytes may lie further back
  _table = apx_media_decoder();
  uint32_t codec = ApxDecoderCodec(t);
  if (_table && !_table->can(codec)) {
    apx_gap([NSString stringWithFormat:@"AVFoundation: sound of the kind '%@' for AVAssetReader (the plugin \"video\" was built without: AUDIO_DECODERS)", ApxMediaCode(t->codec)].UTF8String);
    _table = NULL;
  }
  if (!_table) {
    _error = noDecoder();
    return self;
  }
  NSData *atom = file->_track._apxConfig;
  ApxDecoderSetup s = {.codec = codec, .rate = (int)MIN(t->rate, 1e6), .channels = t->channels};
  if (codec == 'mp4a' && atom) s.config = ApxMediaDecoderConfig(atom.bytes, atom.length, &s.configSize);
  _decoder = _table->open(&s);
  if (!_decoder) _error = undecodable();
  return self;
}
- (void)dealloc {
  if (_decoder) _table->close(_decoder);
}
static float pcm(const uint8_t *p, const ApxMediaTrack *t, int bytes) {
  uint8_t b[8];
  for (int i = 0; i < bytes; i++) b[i] = t->bigEndian ? p[bytes - 1 - i] : p[i];
  if (t->isFloat && bytes == 4) {
    float f;
    memcpy(&f, b, 4);
    return f;
  }
  if (t->isFloat) {
    double d;
    memcpy(&d, b, 8);
    return (float)d;
  }
  if (bytes == 1) return t->codec == 'raw ' ? (b[0] - 128) / 128.0f : (int8_t)b[0] / 128.0f;
  uint32_t v = 0;
  for (int i = 0; i < bytes; i++) v |= (uint32_t)b[i] << 8 * (4 - bytes + i);
  return (float)((int32_t)v / 2147483648.0);
}
- (NSData *)next {
  const ApxMediaTrack *t = _file->_t;
  if (_error) return nil;
  if (!_decoder) {
    int bytes = (t->bits + 7) / 8;
    if (t->channels < 1 || t->channels > 64 || !(t->isFloat ? bytes == 4 || bytes == 8 : bytes >= 1 && bytes <= 4)) {
      _error = undecodable();
      return nil;
    }
    if (_next >= _end) return nil;
    NSData *d = [_file bytesOf:_next];
    if (!d) {
      _error = _file->_error;
      return nil;
    }
    NSUInteger n = d.length / (NSUInteger)bytes / (NSUInteger)t->channels * (NSUInteger)t->channels;
    NSMutableData *out = [NSMutableData dataWithLength:n * sizeof(float)];
    float *to = out.mutableBytes;
    for (NSUInteger i = 0; i < n; i++) to[i] = pcm((const uint8_t *)d.bytes + i * (NSUInteger)bytes, t, bytes);
    _rate = t->rate;
    _channels = t->channels;
    _time = CMTimeGetSeconds([_file timeOf:_next++]);
    return out;
  }
  for (;;) {
    ApxSound s;
    if (_table->sound(_decoder, &s)) {
      _rate = s.rate;
      _channels = s.channels;
      _time = CMTimeGetSeconds([_file timeOf:(uint32_t)s.tag]);
      return [NSData dataWithBytes:s.samples length:(size_t)s.frames * (size_t)s.channels * sizeof(float)];
    }
    if (_drained) return nil;
    if (_next >= _end) {
      _drained = YES;
      _table->send(_decoder, NULL, 0, 0, 0);
      continue;
    }
    NSData *d = [_file bytesOf:_next];
    if (!d) {
      _error = _file->_error;
      return nil;
    }
    if (d.length) _table->send(_decoder, d.bytes, d.length, _next, 0);  // a damaged one is left out
    _next++;
  }
}
@end

// ---- Outputs ----
@implementation AVAssetReaderOutput {
 @package
  __weak AVAssetReader *_reader;
}
- (instancetype)init {
  if ((self = [super init])) _alwaysCopiesSampleData = YES;
  return self;
}
- (AVMediaType)mediaType { return AVMediaTypeVideo; }
- (void)setSupportsRandomAccess:(BOOL)supports {
  _supportsRandomAccess = supports;
  if (supports) apx_gap("AVAssetReaderOutput: supportsRandomAccess (resetForReadingTimeRanges: does nothing)");
}
- (void)resetForReadingTimeRanges:(NSArray<NSValue *> *)ranges {}
- (void)markConfigurationAsFinal {}
- (NSError *)_apxStart:(CMTimeRange)range { return nil; }
- (CMSampleBufferRef)_apxCopyNext:(NSError **)error { return NULL; }
- (void)_apxCancel {}
- (CMSampleBufferRef)copyNextSampleBuffer { return [_reader _apxCopyNextOf:self]; }
@end

static const double GAP_SECONDS = 0.02;
enum { MOST_FRAMES = 1 << 16 };  // of one buffer: what a film says of its rate is no reason to take all the memory
@implementation AVAssetReaderTrackOutput {
  CMTimeRange _range;
  double _from, _until;
  NSLock *_lock;  // guards the next three: `cancelReading` may come while `startReading` makes them
  ApxTrackSamples *_file;
  ApxFilm *_film;
  BOOL _cancelled;
  ApxSoundReader *_sound;
  uint32_t _next;
  // Of sound: what comes out, and where the resampling is.
  AudioStreamBasicDescription _wanted;
  CMFormatDescriptionRef _format;
  NSData *_rest;       // a packet of which not all went out
  double _position;    // of the next frame that goes out, in frames of the source from the beginning of the present packet
  float _before[8];    // the source's last frame
  int64_t _given;      // frames
  double _begins;
  double _goesOn;      // when the next packet begins, if nothing is missing between them
}
+ (instancetype)assetReaderTrackOutputWithTrack:(AVAssetTrack *)track outputSettings:(NSDictionary *)settings { return [[self alloc] initWithTrack:track outputSettings:settings]; }
- (instancetype)initWithTrack:(AVAssetTrack *)track outputSettings:(NSDictionary *)settings {
  if (settings && [track.mediaType isEqual:AVMediaTypeAudio] && settings[AVFormatIDKey] && [settings[AVFormatIDKey] unsignedIntValue] != kAudioFormatLinearPCM)
    [NSException raise:NSInvalidArgumentException format:@"*** -[AVAssetReaderTrackOutput initWithTrack:outputSettings:] AVAssetReaderTrackOutput can only decompress audio to linear PCM"];
  if ((self = [super init])) {
    _track = track;
    _lock = [NSLock new];
    _outputSettings = [settings copy];
    _audioTimePitchAlgorithm = AVAudioTimePitchAlgorithmSpectral;
  }
  return self;
}
- (void)dealloc {
  if (_format) CFRelease(_format);
}
- (AVMediaType)mediaType { return _track.mediaType; }
- (void)_apxCancel {
  [_lock lock];
  _cancelled = YES;
  [_file cancel];
  [_film cancel];
  [_lock unlock];
}
- (void)_apxFilm:(ApxFilm *)film file:(ApxTrackSamples *)file {
  [_lock lock];
  _film = film;
  _file = file;
  if (_cancelled) {
    [file cancel];
    [film cancel];
  }
  [_lock unlock];
}
- (NSError *)_apxStart:(CMTimeRange)range {
  AVAsset *asset = _reader.asset;
  _from = MAX(0, CMTimeGetSeconds(range.start));
  _until = CMTIME_IS_NUMERIC(range.duration) ? _from + CMTimeGetSeconds(range.duration) : INFINITY;
  BOOL seen = [_track.mediaType isEqual:AVMediaTypeVideo], heard = [_track.mediaType isEqual:AVMediaTypeAudio];
  if (_outputSettings && seen) {
    [self _apxFilm:[[ApxFilm alloc] initWithAsset:asset track:_track] file:nil];
    if (!_film) return noDecoder();
    ApxTrackSamples *file = _film.samples;
    if (!file) return _film.empty ? nil : _film.error;
    [self _apxFilm:_film file:file];
    _until = MIN(_until, _file->_ends);
    _next = [_file rankAt:_from];
    return nil;
  }
  [self _apxFilm:nil file:[[ApxTrackSamples alloc] initWithAsset:asset track:_track]];
  if (_file && ![_file open] && _file->_empty) return nil;
  if (![_file open]) return _file ? _file->_error : ApxMediaError(AVErrorUnknown, @"The operation could not be completed", @"The media has no samples to read.");
  if (_outputSettings && heard) {
    if (_file->_t->channels > 8) return undecodable();
    _until = MIN(_until, _file->_t->seconds > _file->_t->start ? _file->_t->seconds : INFINITY);  // which counts what is left empty before it
    _from = MAX(_from, _file->_t->start);
    _sound = [[ApxSoundReader alloc] initWithSamples:_file from:_from];
    return _sound->_error;
  }
  _until = MIN(_until, _file->_ends);
  _next = _file->_samples->shown[[_file rankAt:_from]];
  // UNDOCUMENTED: that the samples begin with the one that the first picture needs.
  while (_next && !_file->_samples->sample[_next].key) _next--;
  return nil;
}
- (CMSampleBufferRef)_apxCopyNext:(NSError **)error {
  if (!_file || !_file->_samples) return NULL;  // a track without samples
  return _sound ? [self _apxCopySound:error] : _film ? [self _apxCopyPicture:error] : [self _apxCopySample:error];
}
static CMSampleBufferRef sampleOf(const void *bytes, size_t length, CMFormatDescriptionRef format, CMItemCount count, CMSampleTimingInfo time, size_t each) {
  CMBlockBufferRef block = NULL;
  CMSampleBufferRef out = NULL;
  // One without bytes is a sample as well: the picture before it stays.
  if (length ? CMBlockBufferCreateWithMemoryBlock(NULL, NULL, length, NULL, NULL, 0, length, kCMBlockBufferAssureMemoryNowFlag, &block) : CMBlockBufferCreateEmpty(NULL, 0, 0, &block)) return NULL;
  if (!length || !CMBlockBufferReplaceDataBytes(bytes, block, 0, length)) CMSampleBufferCreateReady(NULL, block, format, count, 1, &time, 1, &each, &out);
  CFRelease(block);
  return out;
}
- (CMSampleBufferRef)_apxCopySample:(NSError **)error {  // as it is in the file
  const ApxSamples *s = _file->_samples;
  while (_next < s->count) {
    uint32_t number = _next++;
    const ApxSample *one = s->sample + number;
    CMTime shown = [_file timeOf:number];
    double at = CMTimeGetSeconds(shown);
    if (at >= _until) {  // later ones may be shown earlier, and need it
      BOOL last = YES;
      for (uint32_t i = _next; s->reorder && i < s->count && i <= number + 16; i++) last &= CMTimeGetSeconds([_file timeOf:i]) >= _until;
      if (last) return NULL;
    }
    NSData *bytes = [_file bytesOf:number];
    if (!bytes) {
      *error = _file->_error;
      return NULL;
    }
    CMSampleTimingInfo time = {.duration = CMTimeMake(one->length / one->count, shown.timescale), .presentationTimeStamp = shown,
                               .decodeTimeStamp = s->reorder ? CMTimeMake(shown.value - one->shift, shown.timescale) : kCMTimeInvalid};
    CMSampleBufferRef b = sampleOf(bytes.bytes, bytes.length, (__bridge CMFormatDescriptionRef)_track.formatDescriptions.firstObject, one->count, time, bytes.length / one->count);
    if (!b) *error = undecodable();
    if (b && !one->key) {
      NSMutableDictionary *about = ((__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(b, true)).firstObject;
      about[(__bridge id)kCMSampleAttachmentKey_NotSync] = @YES;
      about[(__bridge id)kCMSampleAttachmentKey_DependsOnOthers] = @YES;
    }
    return b;
  }
  return NULL;
}
- (CMSampleBufferRef)_apxCopyPicture:(NSError **)error {
  while (_next < _file->_samples->count) {
    uint32_t rank = _next++;
    CMTime shown = [_file timeOf:_file->_samples->shown[rank]];
    if (CMTimeGetSeconds(shown) >= _until) return NULL;
    ApxFilmPicture *p = [_film pictureOfRank:rank early:nil];
    if (!p) {
      *error = _film.error ?: undecodable();
      return NULL;
    }
    if (p->_rank != rank && _film.unread) {
      *error = _film.error;
      return NULL;
    }
    if (p->_rank != rank) continue;  // this one could not be decoded
    CVPixelBufferRef picture = [p copyBuffer:_outputSettings];
    CMVideoFormatDescriptionRef format = NULL;
    CMSampleBufferRef out = NULL;
    CMSampleTimingInfo time = {.duration = p->_length, .presentationTimeStamp = shown, .decodeTimeStamp = kCMTimeInvalid};
    if (picture && !CMVideoFormatDescriptionCreateForImageBuffer(NULL, picture, &format)) CMSampleBufferCreateReadyWithImageBuffer(NULL, picture, format, &time, &out);
    if (format) CFRelease(format);
    CVPixelBufferRelease(picture);
    if (!out) *error = undecodable();
    return out;
  }
  return NULL;
}

- (void)_apxDescribe:(int)channels rate:(double)rate {
  NSDictionary *s = _outputSettings;
  double wantedRate = [s[AVSampleRateKey] doubleValue];
  int wantedChannels = [s[AVNumberOfChannelsKey] intValue], bits = [s[AVLinearPCMBitDepthKey] intValue];
  BOOL real = [s[AVLinearPCMIsFloatKey] boolValue], big = [s[AVLinearPCMIsBigEndianKey] boolValue], apart = [s[AVLinearPCMIsNonInterleaved] boolValue];
  // UNDOCUMENTED: what comes when the settings leave it open. Here the sound's own rate and channels, and 16 bits.
  if (!(bits == 32 || (real ? bits == 64 : bits == 8 || bits == 16 || bits == 24))) bits = real ? 32 : 16;
  AudioStreamBasicDescription a = {.mSampleRate = wantedRate >= 1000 && wantedRate <= 768000 ? wantedRate : rate, .mFormatID = kAudioFormatLinearPCM,
                                   .mChannelsPerFrame = (UInt32)(wantedChannels > 0 && wantedChannels <= 8 ? wantedChannels : channels), .mBitsPerChannel = (UInt32)bits, .mFramesPerPacket = 1};
  a.mFormatFlags = kAudioFormatFlagIsPacked | (real ? kAudioFormatFlagIsFloat : kAudioFormatFlagIsSignedInteger) | (big ? kAudioFormatFlagIsBigEndian : 0) |
                   (apart ? kAudioFormatFlagIsNonInterleaved : 0);
  a.mBytesPerFrame = a.mBytesPerPacket = (UInt32)bits / 8 * (apart ? 1 : a.mChannelsPerFrame);
  _wanted = a;
  CMAudioFormatDescriptionCreate(NULL, &a, 0, NULL, 0, NULL, NULL, &_format);
}
// UNDOCUMENTED: how channels are mixed. Here one is the mean of all, and others that the sound has not are its first ones again.
static float channelOf(const float *frame, int channels, int wanted, int c) {
  if (wanted != 1) return frame[c % channels];
  float sum = 0;
  for (int i = 0; i < channels; i++) sum += frame[i];
  return sum / (float)channels;
}
static void store(uint8_t *to, const AudioStreamBasicDescription *a, float v) {
  int bytes = (int)a->mBitsPerChannel / 8;
  uint8_t b[8];
  if (a->mFormatFlags & kAudioFormatFlagIsFloat) {
    double d = v;
    memcpy(b, bytes == 8 ? (void *)&d : (void *)&v, (size_t)bytes);
  } else {
    double most = ldexp(1, (int)a->mBitsPerChannel - 1);
    int32_t n = (int32_t)MAX(-most, MIN(most - 1, isfinite(v) ? rint(v * most) : 0));
    memcpy(b, &n, 4);
  }
  for (int i = 0; i < bytes; i++) to[i] = a->mFormatFlags & kAudioFormatFlagIsBigEndian ? b[bytes - 1 - i] : b[i];
}
- (CMSampleBufferRef)_apxCopySound:(NSError **)error {
  for (;;) @autoreleasepool {
    NSData *some = _rest ?: [_sound next];
    _rest = nil;
    if (!some) {
      *error = _sound->_error;
      return NULL;
    }
    int channels = _sound->_channels;
    int64_t frames = (int64_t)(some.length / sizeof(float)) / channels;
    if (channels > 8 || channels < 1 || !(_sound->_rate > 0) || !frames) continue;
    const float *in = some.bytes;
    double start = _sound->_time * _sound->_rate;  // in frames of the source, as all that follows
    if (!_format) {
      [self _apxDescribe:channels rate:_sound->_rate];
      _position = MAX(0, rint(_from * _sound->_rate - start));
      _begins = MAX(_from, _sound->_time);
      memcpy(_before, in, (size_t)channels * sizeof(float));
      if (_position >= frames) {  // it is only there for the ones behind it
        CFRelease(_format);
        _format = NULL;
        continue;
      }
    }
    // A pause in the track, or packets that could not be decoded: what follows has its own time. Times that are only rounded are no pause.
    double lasts = (double)frames / _sound->_rate, next = _begins + (double)_given / _wanted.mSampleRate;
    if (_given && _sound->_time - _goesOn > MAX(0.002, MIN(GAP_SECONDS, lasts / 2)) && _sound->_time > next) {
      _begins = _sound->_time;
      _given = 0;
      _position = 0;
      memcpy(_before, in, (size_t)channels * sizeof(float));
    }
    _goesOn = _sound->_time + lasts;
    int wanted = (int)_wanted.mChannelsPerFrame;
    double step = _sound->_rate / _wanted.mSampleRate;
    int64_t most = isfinite(_until) ? llround((_until - _begins) * _wanted.mSampleRate) - _given : INT64_MAX, count = 0;
    if (most <= 0) return NULL;
    // Between two frames a straight line; the last one of a packet waits for the first one of the next.
    BOOL same = fabs(step - 1) < 1e-9;
    double end = same ? (double)frames : (double)frames - 1;
    if (_position < end) count = MIN(most, (int64_t)ceil((end - _position) / step - 1e-9));
    BOOL more = count > MOST_FRAMES;
    count = MIN(count, MOST_FRAMES);
    size_t bytes = _wanted.mBitsPerChannel / 8;
    BOOL apart = (_wanted.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    NSMutableData *out = [NSMutableData dataWithLength:(NSUInteger)MAX(0, count) * (NSUInteger)wanted * bytes];
    uint8_t *to = out.mutableBytes;
    for (int64_t i = 0; i < count; i++) {
      double p = _position + (double)i * step;
      int64_t whole = (int64_t)floor(p);
      const float *a = whole < 0 ? _before : in + MIN(whole, frames - 1) * channels, *b = in + MIN(MAX(whole + 1, 0), frames - 1) * channels;
      float part = (float)(p - (double)whole);
      for (int c = 0; c < wanted; c++) {
        float x = channelOf(a, channels, wanted, c), y = same ? x : channelOf(b, channels, wanted, c);
        store(to + (size_t)(apart ? c * count + i : i * wanted + c) * bytes, &_wanted, x + (y - x) * part);
      }
    }
    _position += (double)MAX(0, count) * step;
    if (more) {
      _rest = some;
    } else {
      _position -= (double)frames;
      memcpy(_before, in + (frames - 1) * channels, (size_t)channels * sizeof(float));
    }
    if (count <= 0) continue;
    int32_t scale = (int32_t)_wanted.mSampleRate;
    CMSampleTimingInfo time = {.duration = CMTimeMake(1, scale), .presentationTimeStamp = CMTimeMake(llround(_begins * scale) + _given, scale), .decodeTimeStamp = kCMTimeInvalid};
    _given += count;
    CMSampleBufferRef b = sampleOf(out.bytes, out.length, _format, count, time, (size_t)wanted * bytes);
    if (!b) *error = undecodable();
    return b;
  }
}
@end

// ---- The reader ----
@implementation AVAssetReader {
  NSMutableArray<AVAssetReaderOutput *> *_all;
  NSMutableSet<AVAssetReaderOutput *> *_open;  // those with more to come
}
+ (instancetype)assetReaderWithAsset:(AVAsset *)asset error:(NSError **)error { return [[self alloc] initWithAsset:asset error:error]; }
- (instancetype)initWithAsset:(AVAsset *)asset error:(NSError **)error {
  if (!asset) [NSException raise:NSInvalidArgumentException format:@"*** -[AVAssetReader initWithAsset:error:] invalid parameter not satisfying: asset != nil"];
  if ((self = [super init])) {
    _asset = asset;
    _all = [NSMutableArray array];
    _timeRange = CMTimeRangeMake(kCMTimeZero, kCMTimePositiveInfinity);
    NSError *wrong = [asset _apxWait] ? asset->_problem : asset->_error;
    if (error) *error = wrong;
    if (wrong) return nil;
  }
  return self;
}
- (NSArray *)outputs {
  @synchronized(self) {
    return [_all copy];
  }
}
- (BOOL)canAddOutput:(AVAssetReaderOutput *)output {
  if (![output isKindOfClass:AVAssetReaderTrackOutput.class] || output->_reader || self.status != AVAssetReaderStatusUnknown) return NO;
  return [_asset.tracks containsObject:((AVAssetReaderTrackOutput *)output).track];
}
- (void)addOutput:(AVAssetReaderOutput *)output {
  if (![self canAddOutput:output]) [NSException raise:NSInvalidArgumentException format:@"*** -[AVAssetReader addOutput:] The output cannot be added to this reader"];
  output->_reader = self;
  @synchronized(self) {
    [_all addObject:output];
  }
}
- (void)_apxFail:(NSError *)error {
  @synchronized(self) {
    if (_status > AVAssetReaderStatusReading) return;
    _error = error;
    _status = AVAssetReaderStatusFailed;
  }
}
- (BOOL)startReading {
  if (self.status != AVAssetReaderStatusUnknown) [NSException raise:NSInternalInconsistencyException format:@"*** -[AVAssetReader startReading] cannot be called again after reading has already started"];
  NSError *wrong = nil;
  if (apx_is_main_thread() && _asset._apxNeedsMain) {
    apx_gap("AVAssetReader: reading on the main thread, while the film's resource loader needs that thread to load it");
    wrong = ApxMediaError(AVErrorUnknown, @"The operation could not be completed", @"The media cannot be read on this thread.");
  }
  if (!wrong && !_all.count) wrong = ApxMediaError(AVErrorUnknown, @"The operation could not be completed", @"There is nothing to read.");  // UNDOCUMENTED: which error
  for (AVAssetReaderOutput *o in _all) if (!wrong && self.status == AVAssetReaderStatusUnknown) wrong = [o _apxStart:_timeRange];
  if (wrong) {
    [self _apxFail:wrong];
    return NO;
  }
  @synchronized(self) {
    if (_status != AVAssetReaderStatusUnknown) return NO;  // cancelled meanwhile
    _open = [NSMutableSet setWithArray:_all];
    _status = AVAssetReaderStatusReading;
  }
  return YES;
}
- (CMSampleBufferRef)_apxCopyNextOf:(AVAssetReaderOutput *)output {
  @synchronized(self) {
    if (_status == AVAssetReaderStatusUnknown) [NSException raise:NSInternalInconsistencyException format:@"*** -[AVAssetReaderOutput copyNextSampleBuffer] cannot copy next sample buffer before the reader is started"];
    if (_status != AVAssetReaderStatusReading || ![_open containsObject:output]) return NULL;
  }
  NSError *wrong = nil;
  CMSampleBufferRef b;
  @synchronized(output) {
    b = [output _apxCopyNext:&wrong];
  }
  if (b) return b;
  if (wrong) [self _apxFail:wrong];
  @synchronized(self) {
    [_open removeObject:output];
    if (!_open.count && _status == AVAssetReaderStatusReading) _status = AVAssetReaderStatusCompleted;
  }
  return NULL;
}
- (void)cancelReading {
  @synchronized(self) {
    if (_status <= AVAssetReaderStatusReading) _status = AVAssetReaderStatusCancelled;
  }
  for (AVAssetReaderOutput *o in _all) [o _apxCancel];
}
@end
