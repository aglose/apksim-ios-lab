# apksim iOS Browser Simulator Prototype

Self-contained prototype exploring an iOS simulator running inside a web browser / browser container with an `apksim`-compatible control protocol.

## What Is Included
- **`wasm/ios_uikit_runtime.c` -> `public/ios_uikit_runtime.wasm`**: Real C -> `wasm32` CoreGraphics/UIKit framebuffer runtime compiled via LLVM `clang --target=wasm32` + `wasm-ld`. Renders interactive iOS screens (Home/Counter, Maps/Location, Sensors/Health, Push/Biometrics + live APNs banners) directly into WASM linear RGBA32 memory.
- **`public/sim-engine.js`**: Isomorphic (Browser + Node.js) control engine exposing `ping`, `stats`, `display`, `nodes`, `viewtree`, `tap X Y`, `tap-text TEXT`, `appearance dark|light`, `rotate`, `location LAT LNG`, `biometrics match|nomatch`, `bluetooth on|off`, `push TITLE BODY`, `sensor steps N`, `health steps N`, and `shot` (PNG).
- **`public/macho-inspector.js`**: 100% client-side `.ipa` / `.app.zip` inspector parsing ZIP directories (stored + deflate), XML and binary `bplist00` `Info.plist` files, and Thin/FAT Mach-O headers (`arm64`/`x86_64`, `PLATFORM_IOS` vs `PLATFORM_IOSSIMULATOR`, FairPlay `cryptid`, linked dylibs).
- **`server.mjs` + `Dockerfile` + `package.json`**: Zero-dependency container/WebContainer deployment with COOP/COEP headers, headless HTTP control API (`/api/control`, `/api/shot.png`), and optional `APKSIM_BEAM_URL` bridge to a remote macOS worker for unmodified native `.ipa` binaries.

## Quick Start
```bash
./build-wasm.sh        # Rebuild public/ios_uikit_runtime.wasm (requires clang --target=wasm32 + wasm-ld)
node server.mjs        # Start on http://127.0.0.1:8090
python3 verify.py      # Run automated end-to-end verification
```

## Docker
```bash
docker build -t apksim-ios-browser-proto .
docker run --rm -p 8090:8090 apksim-ios-browser-proto
```
