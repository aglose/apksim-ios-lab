# Third-party notices

apksim itself is Apache License 2.0 (see [LICENSE](LICENSE) and [NOTICE](NOTICE)). It builds on, downloads, or (in
release tarballs and the Linux image) redistributes the components below, each under its own license. Versions are
those `scripts/setup.sh` fetches at the time of writing. Not every jar carries its own license text (Robolectric's do
not), so notices whose license requires them to travel with copies are reproduced below the table. This list is a
good-faith summary, not legal advice.

| Component | Used for | License |
|---|---|---|
| [Robolectric](https://github.com/robolectric/robolectric) (`robolectric`, `shadows-framework`, `sandbox`, `nativeruntime`, `annotations`, ...) | Android framework runtime on the JVM | MIT (some files copied from Android: Apache 2.0); notice below |
| Android framework (`android-all-instrumented`, Robolectric's build of AOSP) and `libandroid_runtime`, fonts in `work/runtime` | The framework apps run on | Apache 2.0 (fonts: see the font files' own licenses, SIL OFL / Apache 2.0) |
| [ASM](https://asm.ow2.io/) | Class inspection and rewriting | BSD 3-Clause |
| [Bouncy Castle](https://www.bouncycastle.org/) (`bcprov`) | `BKS` keystore and crypto providers | MIT (Bouncy Castle License) |
| [Conscrypt](https://github.com/google/conscrypt) | TLS provider apps expect | Apache 2.0 |
| [ICU4J](https://github.com/unicode-org/icu) and ICU's data (`work/runtime/icu/icudt.dat`) | `android.icu`, the framework's ICU | Unicode License |
| [Guava](https://github.com/google/guava), `failureaccess`, `listenablefuture`, `j2objc-annotations`, `error_prone_annotations` | Robolectric dependencies | Apache 2.0 |
| [JUnit 4](https://junit.org/junit4/), [Hamcrest 1.3](https://github.com/hamcrest/JavaHamcrest) | Test runner | EPL 1.0 / BSD 3-Clause |
| [AndroidX Test](https://developer.android.com/jetpack/androidx/releases/test) (`monitor`, `espresso-idling-resource`) | Instrumentation tests | Apache 2.0 |
| [SnakeYAML](https://bitbucket.org/snakeyaml/snakeyaml), `sqlite4java`, `javax.inject`, `javax.annotation-api`, `jspecify`, `auto-value-annotations`, `test-parameter-injector` | Robolectric dependencies | Apache 2.0 (`javax.annotation-api`: CDDL 1.1 + GPLv2 with Classpath Exception) |
| [Eclipse Temurin](https://adoptium.net/) JDK 24 (jlinked into release tarballs as `work/jre`) | Java runtime | GPLv2 with Classpath Exception |
| [ANGLE](https://chromium.googlesource.com/angle/angle) (from `work/runtime/gles` or the Android SDK emulator) | Offscreen GLES in test runs | BSD 3-Clause |
| [OpenH264](https://github.com/cisco/openh264) (Linux image, loaded at run time from the distribution's package) | H.264 encoding for `apksim serve` | BSD 2-Clause (Cisco's binary distribution has its own terms) |
| [libvpx](https://chromium.googlesource.com/webm/libvpx/) (Linux image, loaded at run time from the distribution's package) | VP9 encoding for `apksim serve` | BSD 3-Clause |
| [Opus](https://opus-codec.org/) `libopus` (Linux image, loaded at run time from the distribution's package; macOS uses AudioToolbox's own encoder) | Opus encoding of the app's sound for `apksim serve` tabs that ask for it | BSD 3-Clause |
| [x264](https://www.videolan.org/developers/x264.html) (Linux image built with `--build-arg ENABLE_X264=1` only; not in the published image; loaded at run time) | Optional High Profile H.264 encoding for `apksim serve` | GPL-2.0 or later |
| [FFmpeg](https://ffmpeg.org/) 7.1.5 (Linux image: libavcodec's H.264, AAC and MP3 decoders, libswscale and libavutil only; the HEVC decoder too in an image built with `VIDEO_DECODERS=h264,hevc`; built from the release tarball at https://ffmpeg.org/releases/ and linked statically into `libvtdecoder.so` and `libsimaudio.so`) | H.264, AAC and MP3 decoding for MediaCodec, and H.264 for libwebrtc, on Linux | LGPL 2.1 or later (no GPL parts, no external libraries; its source is the tarball named in `docker/Dockerfile`, and the object files can be relinked with a modified FFmpeg by rebuilding the image) |
| Mesa (Linux image) | Software GLES/EGL | MIT and others |
| FFmpeg 7.1.5 (the Linux iOS runner's plugin `video`, not in its image: libavcodec's H.264, AAC and MP3 decoders, HEVC and VP9 when it is built with them, libswscale and libavutil, linked statically into `libapxvideo.so`; the sources, their SHA-256 and the line for configure are in the plugin's `LICENSES/`) | Decoding films and sounds | LGPL 2.1 or later (no GPL parts, no external libraries) |
| Mesa's OSMesa and [LLVM](https://llvm.org/) (the Linux iOS runner's plugin `opengl`, not in its image; their notices are in the plugin's `LICENSES/`) | Software OpenGL ES | MIT and others; Apache 2.0 with LLVM exceptions |
| [WPE WebKit](https://wpewebkit.org/) and the libraries it needs, as Debian packages them (the Linux iOS runner's plugin `web`, not in its image; the plugin's `LICENSES/` has each notice and the address of each source) | Web pages | LGPL 2.1, BSD and others |
| [NeXTSTEP mapping 0.1](https://www.unicode.org/Public/MAPPINGS/VENDORS/NEXT/NEXTSTEP.TXT) | NSString text conversion in the Linux iOS runner | Copyright © 1991–1999 Unicode, Inc. Used under the permission in the mapping file. |
| [Unicode CLDR](https://cldr.unicode.org/) 43 locale data (`experimental/ios-linux-macho/frameworks/Foundation/format`: in the Linux iOS runner's `ApksimKit.dylib`) | Dates, numbers, units and lists in 21 languages | Unicode License (`UNICODE-LICENSE.txt` beside the data) |
| [QuickJS-ng](https://github.com/quickjs-ng/quickjs) 0.19.0 (fetched by `experimental/ios-linux-macho/javascriptcore/fetch.py`; in the Linux iOS runner's `JavaScriptCore.dylib`) | The script engine under JavaScriptCore | MIT (`LICENSE.quickjs-ng.txt` beside the runner in the image) |
| [dotnet/macios](https://github.com/dotnet/macios) (commit `0ce48694987fcd2d21d3f4562c42b0fe988b29cd`; AudioToolbox and AVFAudio numeric constants in `experimental/ios-linux-macho/sdk/include/AudioToolbox/`) | Numeric constants for audio file and converter APIs | MIT |
| [Atkinson Hyperlegible Next](https://github.com/googlefonts/atkinson-hyperlegible-next) and [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono) (`website/assets/fonts`: the documentation site only, not in a release) | The site's text and code fonts | SIL Open Font License 1.1 (the two license files are beside the fonts) |
| [SimSlim](https://github.com/MobAI-App/simslim) (names of services compared with its list, and where the simulator keeps its overrides; `native/ios/coresim/sim_diet.c`) | The iOS simulator without the background services an app does not need | MIT; notice below |

The Compose test app in `testapks/composeapp` depends on AndroidX, Compose, Kotlin, ExoPlayer/Media3, OkHttp and
other libraries (Apache 2.0) that Gradle resolves when it is built; its `webrtc` module on
`io.getstream:stream-webrtc-android` (Apache 2.0, with libwebrtc, BSD 3-Clause). Neither ships in a release or the image.

Running an APK does not change the APK's own license, and apksim's license does not apply to it.

## NeXTSTEP mapping

> Copyright (c) 1991-1999 Unicode, Inc.  All Rights reserved.
>
> This file is provided as-is by Unicode, Inc. (The Unicode Consortium).
> No claims are made as to fitness for any particular purpose.  No
> warranties of any kind are expressed or implied.  The recipient
> agrees to determine applicability of information provided.  If this
> file has been provided on optical media by Unicode, Inc., the sole
> remedy for any claim will be exchange of defective media within 90
> days of receipt.
>
> Unicode, Inc. hereby grants the right to freely use the information
> supplied in this file in the creation of products supporting the
> Unicode Standard, and to make copies of this file in any form for
> internal or external distribution as long as this notice remains
> attached.

## Robolectric

```
The MIT License

Copyright (c) 2010 Xtreme Labs, Pivotal Labs and Google Inc.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

A subset of Robolectric's files, mostly copied from Android's sources, are under the Apache License 2.0 instead (the
same text as [LICENSE](LICENSE)) and say so in their headers.

`apksim.jar` carries modified copies of Robolectric 4.18.1 files, placed ahead of Robolectric's on the class path
(`runtime/src/main/java/org/robolectric/`): `InvokeDynamicSupport`, `ShadowInvalidator` and
`ShadowContextWrapper` (MIT, as above), and
`CppApkAssets` and `ResourceString` (transliterated from Android's sources; Apache 2.0). Each says in its header what
was changed.

## SimSlim

```
MIT License

Copyright (c) 2026 Interlap

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

`native/ios/coresim/sim_diet.c` has a list of its own, made from what the simulator loads, and no code of SimSlim. Its list and notes
helped to choose: most names are in both.
