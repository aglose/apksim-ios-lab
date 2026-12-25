#import <AVFAudio/AVFAudio.h>
#import <stdio.h>
#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "failure at %d: %s\n", __LINE__, #expr); return 1; } } while (0)

int main(void) {
  @autoreleasepool {
    AVAudioFormat *planar = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
    AVAudioFormat *packed = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16 sampleRate:48000
                                                               channels:2 interleaved:YES];
    CHECK(planar.standard && !planar.interleaved && packed.interleaved && !packed.standard);
    CHECK(packed.streamDescription->mBytesPerFrame == 4 && packed.streamDescription->mBitsPerChannel == 16);
    CHECK([packed isEqual:[[AVAudioFormat alloc] initWithStreamDescription:packed.streamDescription]]);
    CHECK([planar isEqual:[[AVAudioFormat alloc] initWithSettings:planar.settings]]);
    CHECK(![[AVAudioFormat alloc] initStandardFormatWithSampleRate:0 channels:2]);
    NSData *kept = [NSKeyedArchiver archivedDataWithRootObject:packed requiringSecureCoding:YES error:nil];
    CHECK([packed isEqual:[NSKeyedUnarchiver unarchivedObjectOfClass:AVAudioFormat.class fromData:kept error:nil]]);
    for (id<AVAudioMixing> node in @[ [AVAudioPlayerNode new], [AVAudioMixerNode new] ]) CHECK(node.volume == 1 && node.pan == 0);
    CHECK(![[AVAudioPCMBuffer alloc] initWithPCMFormat:packed frameCapacity:UINT32_MAX]);
    AVAudioPCMBuffer *input = [[AVAudioPCMBuffer alloc] initWithPCMFormat:planar frameCapacity:32];
    AVAudioPCMBuffer *output = [[AVAudioPCMBuffer alloc] initWithPCMFormat:packed frameCapacity:32];
    CHECK(input.stride == 1 && output.stride == 2);
    CHECK(!input.int16ChannelData && !output.floatChannelData && !output.int32ChannelData);
    CHECK(output.int16ChannelData[1] == output.int16ChannelData[0] + 1);
    CHECK(output.audioBufferList->mNumberBuffers == 1 && input.audioBufferList->mNumberBuffers == 2);
    input.frameLength = 7;
    CHECK(input.audioBufferList->mBuffers[1].mDataByteSize == 28 && input.mutableAudioBufferList->mBuffers[1].mDataByteSize == 128);
    input.floatChannelData[0][2] = -0.25f;
    input.floatChannelData[1][2] = 0.5f;
    AVAudioPCMBuffer *copy = [input copy];
    CHECK(copy.frameCapacity == 32 && copy.frameLength == 7);
    CHECK(copy.floatChannelData[1] != input.floatChannelData[1] && copy.floatChannelData[1][2] == 0.5f);
    AVAudioConverter *converter = [[AVAudioConverter alloc] initFromFormat:planar toFormat:packed];
    CHECK([converter convertToBuffer:output fromBuffer:copy error:NULL]);
    CHECK(output.frameLength == 7 && output.int16ChannelData[0][4] == -8192 && output.int16ChannelData[1][4] == 16384);
    CHECK(output.audioBufferList->mBuffers[0].mDataByteSize == 28);
    BOOL rejected = NO;
    @try { input.frameLength = 33; } @catch (NSException *e) { rejected = [e.name isEqual:NSInvalidArgumentException]; }
    CHECK(rejected && input.frameLength == 7);

    AVAudioApplication *app = AVAudioApplication.sharedInstance;
    CHECK(app == AVAudioApplication.sharedInstance && (NSInteger)app.recordPermission == (NSInteger)AVAudioSession.sharedInstance.recordPermission);
    CHECK([app setInputMuted:YES error:NULL] && app.inputMuted);
    CHECK([app setInputMuted:NO error:NULL] && !app.inputMuted);
    NSError *error = nil;
    NSURL *file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"unsupported.wav"]];
    CHECK(![[AVAudioFile alloc] initForWriting:file settings:packed.settings error:&error]);
    CHECK(error.code == AVErrorOperationNotSupportedForAsset && ![NSFileManager.defaultManager fileExistsAtPath:file.path]);
    CHECK(![[AVAudioFile alloc] initForReading:file error:&error]);
    AVAudioEngine *engine = [AVAudioEngine new];
    AVAudioPlayerNode *player = [AVAudioPlayerNode new];
    [engine attachNode:player];
    [engine connect:player to:engine.mainMixerNode format:planar];
    CHECK(player.engine == engine && [engine.attachedNodes containsObject:player]);
    CHECK([player outputFormatForBus:0] == planar && [engine.mainMixerNode inputFormatForBus:0] == planar);
    CHECK(engine.mainMixerNode.nextAvailableInputBus == 1 && !player.playing);
    AVAudioUnitEQ *eq = [[AVAudioUnitEQ alloc] initWithNumberOfBands:2];
    eq.bands[0].filterType = AVAudioUnitEQFilterTypeHighPass;
    eq.bands[0].bypass = NO;
    eq.bands[0].frequency = 250;
    eq.bands[0].gain = 4;
    eq.globalGain = -6;
    CHECK(eq.bands.count == 2 && eq.bands[0].frequency == 250 && eq.bands[1].gain == 0 && eq.globalGain == -6);
    AVAudioUnitTimePitch *pitch = [AVAudioUnitTimePitch new];
    CHECK(pitch.rate == 1 && pitch.pitch == 0 && pitch.overlap == 8);
    pitch.pitch = 50;
    pitch.rate = 0.5;
    CHECK(pitch.rate == 0.5 && pitch.pitch == 50);
    __block BOOL rendered = NO;
    AVAudioSourceNode *source = [[AVAudioSourceNode alloc] initWithFormat:packed
        renderBlock:^OSStatus(BOOL *silent, const AudioTimeStamp *time, AVAudioFrameCount frames, AudioBufferList *data) {
      rendered = YES;
      return 0;
    }];
    CHECK(source.numberOfInputs == 0 && [source outputFormatForBus:0] == packed);
    [engine attachNode:source];
    [engine attachNode:eq];
    [engine attachNode:pitch];
    [engine connect:source to:eq format:packed];
    [engine connect:eq to:pitch format:packed];
    [engine connect:pitch to:engine.mainMixerNode format:packed];
    CHECK([eq inputFormatForBus:0] == packed && engine.mainMixerNode.nextAvailableInputBus == 2);
    dispatch_semaphore_t signaled = dispatch_semaphore_create(0);
    [player scheduleBuffer:input completionHandler:^{ dispatch_semaphore_signal(signaled); }];
    [player play];
    CHECK(dispatch_semaphore_wait(signaled, DISPATCH_TIME_NOW) != 0);
    [engine prepare];
    CHECK([engine startAndReturnError:NULL] && engine.running);
    CHECK(player.lastRenderTime.sampleTimeValid && player.lastRenderTime.hostTimeValid);
    CHECK(!dispatch_semaphore_wait(signaled, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)));
    [player pause];
    CHECK(!player.playing);
    [engine stop];
    CHECK(!engine.running && !rendered);
    [engine detachNode:player];
    CHECK(!player.engine && engine.mainMixerNode.nextAvailableInputBus == 0);
    return 0;
  }
}
