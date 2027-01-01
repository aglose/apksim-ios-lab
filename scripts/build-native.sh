#!/bin/bash
# Builds the native window. The app's own dylib must be arm64 like the JVM.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/scripts/jdk.sh"   # JNI headers
mkdir -p "$ROOT/work/runtime"
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" \
  -framework Cocoa -framework Accelerate -framework QuartzCore -framework Metal -framework SceneKit -framework IOSurface -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework UniformTypeIdentifiers -framework AuthenticationServices \
  -o "$ROOT/work/runtime/libsimwindow.dylib.new" "$ROOT/native/simwindow.m" "$ROOT/native/canvas.m"
clang -O2 -dynamiclib -Wno-deprecated-declarations -I"$JDK/include" -I"$JDK/include/darwin" \
  -framework AudioToolbox "$ROOT/native/aaudio.c" -o "$ROOT/work/runtime/libelfloader.dylib.new" "$ROOT/native/elfloader.c" "$ROOT/native/bionic.c" "$ROOT/native/bionic_common.c" "$ROOT/native/bionic_libc.c" "$ROOT/native/bionic_sys.c" "$ROOT/native/bionic_wchar.c" "$ROOT/native/bionic_net.c" "$ROOT/native/bionic_events.c" "$ROOT/native/jnibridge.c" "$ROOT/native/jnigraphics.c" "$ROOT/native/assets.c" "$ROOT/native/alooper.c" "$ROOT/native/atrace.c" "$ROOT/native/crashnotes.c" "$ROOT/native/rawsyscalls.c"
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -framework Metal -framework Foundation \
  -o "$ROOT/work/runtime/libgpushader.dylib.new" "$ROOT/native/gpushader.m"
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" \
  -framework VideoToolbox -framework CoreMedia -framework CoreVideo -framework CoreFoundation -framework Accelerate \
  -o "$ROOT/work/runtime/libvtdecoder.dylib.new" "$ROOT/native/videotoolbox.m"
# apksim serve's H.264 stream (dev.apksim.video.H264Encoder).
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" \
  -framework VideoToolbox -framework CoreMedia -framework CoreVideo -framework CoreFoundation \
  -o "$ROOT/work/runtime/libh264enc.dylib.new" "$ROOT/native/h264enc.m"
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" \
  -framework AudioToolbox -framework CoreAudio -framework Foundation \
  -o "$ROOT/work/runtime/libsimaudio.dylib.new" "$ROOT/native/audio.m"
# apksim serve's sound as Opus (dev.apksim.video.OpusEncoder): AudioToolbox's own Opus encoder.
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -framework AudioToolbox \
  -o "$ROOT/work/runtime/libaudioenc.dylib.new" "$ROOT/native/opusenc.m"
# Warm launches (Standby.java): the standby's socket hand-off and the launcher's client.
clang -O2 -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -o "$ROOT/work/runtime/libstandby.dylib.new" "$ROOT/native/standby.c"
clang -O2 -o "$ROOT/work/runtime/apksim-client.new" "$ROOT/native/apksim-client.c"
# Unused heap pages given back while idle (HeapTrim.java).
clang -O2 -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -o "$ROOT/work/runtime/libheaptrim.dylib.new" "$ROOT/native/heaptrim.c"
# The screen as shared IOSurfaces for a host on the same Mac (SharedSurface.java, `surfacewatch`).
clang -O2 -fobjc-arc -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -framework Foundation -framework IOSurface \
  -o "$ROOT/work/runtime/libsharedsurface.dylib.new" "$ROOT/native/sharedsurface.m"
# The scheduling class of the threads a launch waits for (ThreadQos.java).
clang -O2 -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -o "$ROOT/work/runtime/libthreadqos.dylib.new" "$ROOT/native/threadqos.c"
# --no-network: Java's IPv4 loopback connects over IPv4 sockets, which the sandbox allows (loopback.c).
clang -O2 -dynamiclib -o "$ROOT/work/runtime/libloopback.dylib.new" "$ROOT/native/loopback.c"
# External storage at /storage/emulated/0 (DevicePaths): file calls on it reach the data slot's sdcard folder.
clang -O2 -dynamiclib -I"$JDK/include" -I"$JDK/include/darwin" -o "$ROOT/work/runtime/libdevicepaths.dylib.new" "$ROOT/native/devicepaths.c"
# The system shell (`apksim os`, docs/multi-app.md): several apps' screens in one window, from their shared surfaces.
clang -O2 -fobjc-arc -Wall -framework Cocoa -framework QuartzCore -framework IOSurface -framework ImageIO \
  -framework CoreText -framework CoreImage -framework UniformTypeIdentifiers -lbsm -o "$ROOT/work/runtime/apksim-shell.new" "$ROOT/native/shell.m" "$ROOT/native/surfaceclient.m"
# iOS runners (macOS only; docs/internals/ios.md, docs/internals/ios-protocol.md).
if [[ "$(uname -s)" == Darwin ]]; then
  # Diet Headless CoreSimulator runner (`--ios-backend coresim`).
  clang -O2 -fobjc-arc -Wall -Wextra -I"$ROOT/native/ios/common" \
    -framework Foundation -framework CoreFoundation -framework CoreGraphics \
    -framework ImageIO -framework IOSurface -framework VideoToolbox \
    -framework CoreMedia -framework CoreVideo \
    -o "$ROOT/work/runtime/apksim-ios-coresim.new" \
    "$ROOT/native/ios/coresim/main.m" \
    "$ROOT/native/ios/coresim/sim_pool.m" \
    "$ROOT/native/ios/coresim/sim_install.c" \
    "$ROOT/native/ios/coresim/sim_app.c" \
    "$ROOT/native/ios/coresim/sim_diet.c" \
    "$ROOT/native/ios/coresim/sim_capture.m" \
    "$ROOT/native/ios/coresim/sim_input.m" \
    "$ROOT/native/ios/coresim/sim_a11y.m" \
    "$ROOT/native/ios/coresim/sim_controls.m" \
    "$ROOT/native/ios/common/ios_protocol.c" \
    "$ROOT/native/ios/common/ios_encoder.m" \
    "$ROOT/native/ios/common/ios_archive.m"
  # Single-process Apple Silicon iOS-on-Mac launcher (`--ios-backend uikitmac`).
  clang -O2 -fobjc-arc -Wall -Wextra -I"$ROOT/native/ios/common" \
    -framework Foundation -framework CoreFoundation -framework Security \
    -o "$ROOT/work/runtime/apksim-ios-uikitmac.new" \
    "$ROOT/native/ios/uikitmac/launcher.m" \
    "$ROOT/native/ios/uikitmac/wrapper.m" \
    "$ROOT/native/ios/uikitmac/codesign.m" \
    "$ROOT/native/ios/common/ios_archive.m"
  # In-process UIKitForMac shim injected via DYLD_INSERT_LIBRARIES on Apple Silicon (Mac Catalyst ABI).
  if [[ "$(uname -m)" == arm64 ]]; then
    MAC_SDK="$(xcrun --show-sdk-path)"
    clang -O2 -fobjc-arc -dynamiclib -Wall -Wextra \
      -target arm64-apple-ios15.0-macabi \
      -isysroot "$MAC_SDK" \
      -iframework "$MAC_SDK/System/iOSSupport/System/Library/Frameworks" \
      -L"$MAC_SDK/System/iOSSupport/usr/lib" \
      -install_name @rpath/libapksim_ios_shim.dylib \
      -I"$ROOT/native/ios/common" \
      -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
      -framework CoreFoundation -framework Security -framework ImageIO \
      -framework VideoToolbox -framework CoreMedia -framework CoreVideo \
      -o "$ROOT/work/runtime/libapksim_ios_shim.dylib.new" \
      "$ROOT/native/ios/uikitmac/shim_init.m" \
      "$ROOT/native/ios/uikitmac/shim_capture.m" \
      "$ROOT/native/ios/uikitmac/shim_input.m" \
      "$ROOT/native/ios/uikitmac/shim_tree.m" \
      "$ROOT/native/ios/uikitmac/shim_net.m" \
      "$ROOT/native/ios/uikitmac/shim_controls.m" \
      "$ROOT/native/ios/common/ios_protocol.c" \
      "$ROOT/native/ios/common/ios_encoder.m" \
      "$ROOT/native/ios/common/ios_archive.m"
  fi
  SIM_SDK="$(xcrun --sdk iphonesimulator --show-sdk-path 2>/dev/null || true)"
  if [[ -n "$SIM_SDK" ]]; then
    clang -O2 -fobjc-arc -dynamiclib -Wall -Wextra -Werror \
      -target arm64-apple-ios15.0-simulator \
      -isysroot "$SIM_SDK" \
      -DAPKSIM_SIM_SHIM_ONLY=1 \
      -install_name @rpath/libapksim_ios_sim_shim.dylib \
      -I"$ROOT/native/ios/common" \
      -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics \
      -framework CoreFoundation -framework Security \
      -o "$ROOT/work/runtime/libapksim_ios_sim_shim.dylib.new" \
      "$ROOT/native/ios/coresim/sim_shim.m" \
      "$ROOT/native/ios/uikitmac/shim_tree.m" \
      "$ROOT/native/ios/uikitmac/shim_net.m"
    codesign --force --sign - "$ROOT/work/runtime/libapksim_ios_sim_shim.dylib.new" >/dev/null 2>&1 || true
  fi
fi
mv -f "$ROOT/work/runtime/apksim-client.new" "$ROOT/work/runtime/apksim-client"
mv -f "$ROOT/work/runtime/apksim-shell.new" "$ROOT/work/runtime/apksim-shell"
if [[ "$(uname -s)" == Darwin ]]; then
  mv -f "$ROOT/work/runtime/apksim-ios-coresim.new" "$ROOT/work/runtime/apksim-ios-coresim"
  mv -f "$ROOT/work/runtime/apksim-ios-uikitmac.new" "$ROOT/work/runtime/apksim-ios-uikitmac"
  if [[ -f "$ROOT/work/runtime/libapksim_ios_shim.dylib.new" ]]; then
    mv -f "$ROOT/work/runtime/libapksim_ios_shim.dylib.new" "$ROOT/work/runtime/libapksim_ios_shim.dylib"
  fi
  if [[ -f "$ROOT/work/runtime/libapksim_ios_sim_shim.dylib.new" ]]; then
    mv -f "$ROOT/work/runtime/libapksim_ios_sim_shim.dylib.new" "$ROOT/work/runtime/libapksim_ios_sim_shim.dylib"
  fi
fi
# Rename into place, so running instances keep the libraries they mapped.
for l in libsimwindow libelfloader libgpushader libvtdecoder libh264enc libsimaudio libaudioenc libstandby libheaptrim libthreadqos libloopback libdevicepaths libsharedsurface; do mv -f "$ROOT/work/runtime/$l.dylib.new" "$ROOT/work/runtime/$l.dylib"; done
