EXITS = 0
GAPS = {
    "AudioToolbox: AudioConverterNew (AVAudioConverter converts PCM)",
    "AudioToolbox: audio units",
    "VideoToolbox: no video decoder",
    "VideoToolbox: no video encoder",
}


def check(app):
    app.expect(app.gaps() == GAPS, app.tail())
    app.expect(any("Media buffers OK" in line for line in app.log), app.tail())
