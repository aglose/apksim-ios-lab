# OpenGL ES over Mesa

`runtime/gles.c` opens Mesa's `libOSMesa.so.8`, a software renderer, when an app makes its first `EAGLContext`. The library is **not in the
image**: without it `EAGLContext` answers nil, as on a device that lacks the version asked for, with the gap
`OpenGL ES (libOSMesa.so.8 is not installed)`. An app that only links the framework opens nothing and pays nothing.

## What it costs, and why it is not in the image

Ubuntu 24.04, arm64 (`noble-updates`), December 2026:

| Package | to fetch | on disk |
|---|---|---|
| `libosmesa6` 25.1.7 | 3.3 MB | 14.6 MB |
| `libllvm20`, which it needs to compile shaders | 29.3 MB | 135.8 MB |
| `libdrm2`, `libxml2`, `libicu74`, `libedit2`, `libbsd0` | 11.7 MB | 39 MB |
| together | 44 MB | 187 MB |

That is half again the size of the image, for the few apps that draw with OpenGL ES. EGL without a surface is larger (`mesa-libgallium` 46 MB
and the libraries of X11, Wayland and GBM, besides LLVM). A Mesa built without LLVM would be small, and its other renderer needs
more than 4 seconds where this one needs 0.05 (600 x 400 pixels, emulated processor). To add it:

    FROM the-runner's-image
    USER root
    RUN apt-get update && apt-get install -y --no-install-recommends libosmesa6 && rm -rf /var/lib/apt/lists/*

Mesa is under the MIT licence and LLVM under Apache 2.0 with LLVM's exception; nothing of them is in this repository. The names, values and
signatures of `sdk/include/OpenGLES/ES2` and `ES3` are made from the Khronos registry's headers (MIT licence, notice in the files).

A process has about 60 MB more with the library open and 100 MB with a context. The first use of each shader compiles it, which on an
emulated processor takes seconds (`GALLIVM_PERF=no_opt` in the runner's environment makes that shorter and the drawing half as slow again). No time was taken on a real
arm64 machine.

## What is there

- `EAGLContext` for versions 2 and 3, share groups, contexts on several threads; `CAEAGLLayer` with its three colour formats. Presenting
  reads the renderbuffer back into a picture that becomes the layer's contents.
- The functions of OpenGL ES 3.0 and those of the extensions in `ES2/glext.h`, 330 in all, and shaders in GLSL ES 1.00 and 3.00.
- `GLKView` with depth, stencil, four samples and `snapshot`, and `GLKViewController`.
- `CVOpenGLESTextureCache`: a texture gets a **copy** of the pixel buffer. What is drawn into the texture through a framebuffer is written to the buffer
  by `glFlush` and `glFinish` (which each read such a texture back as long as its framebuffer is bound); without one of them it is not there. What is written to
  the buffer after the texture was made does not reach the texture: an app has to ask the cache for another one, as most do for each picture.

OSMesa has contexts of desktop OpenGL 3.3 only. `gles.c` holds what differs: shaders without a `#version`, formats in BGRA and unsized
floats, what the context says of itself, the older extensions, and four functions with several arguments on the stack, which Darwin packs
and Linux does not.

## What is not

- OpenGL ES 1 (gap `EAGLContext: OpenGL ES 1 is not available`), PVRTC and ASTC textures (not among the extensions; an error and a gap on use), shaders
  of 3.1. Of GLKit the mathematics, effects and texture loader.
- `presentRenderbuffer:atTime:` and `afterMinimumDuration:` present at once. The contents of a renderbuffer stay after it was presented,
  also without retained backing.
- Framebuffer 0 is a small buffer that nobody sees; on a device there is none, and drawing to it is an error.
- A program whose attributes leave place 0 unused may draw nothing, as in desktop OpenGL's older profile. Not looked into.
- What a shader is allowed to do beyond OpenGL ES's limits (sizes, precision) is Mesa's to say, so an app that works here may still fail on a phone.

UNDOCUMENTED, so guessed: the texts of `kEAGL...` constants, the errors of the texture cache, and that a `GLKView` whose
`enableSetNeedsDisplay` is NO does not draw when it appears.

## How it was checked

`apps/CheckOpenGLES` reads pixels: version 2 over a layer with depth, a BGRA texture and vertices in the app's memory; version 3 in a `GLKView`
with instances, a vertex array, a uniform block and four samples; blits, array textures, half floats, share groups on a queue, the
older way to resolve samples, a pixel buffer's texture, and a controller's frames. Where the library is missing it checks the refusal
only, and says so; `APKSIM_TEST_OPENGLES=1` makes it insist. CI has no Mesa, so there it is the refusal.
