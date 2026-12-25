# Metal and MetalKit in software

What an app gets from `import Metal` and `import MetalKit` here, how it works, what it costs, what is guessed and what is missing. There is no
graphics processor in the container, so this is one: a device that runs its commands on the machine's own processor.

## When an app gets a device

`MTLCreateSystemDefaultDevice()` gives one **unless the app brings compiled shaders** (`*.metallib` anywhere in its bundle). Then it answers nil,
as before there was any Metal here, and a gap names the file.

Why not always: an app with compiled shaders that gets a device goes on, makes its library, gets an error for it, and most such apps end there
(`try!`, a fatal error in an engine). With nil it takes the way that it has for a device without Metal, if it has one, and that is the way which it
took until now. So nobody is worse off. An app without compiled shaders only clears and copies, or brings its shaders as text
(`makeLibrary(source:)`), and both work. The runner's option `--ios-metal on|off` decides otherwise. When compiled shaders run, the rule goes.

The device says it is `apksim software renderer`, of the families Apple 1 and 2 and Common 1, so that apps ask for nothing newer: no ray tracing, no
mesh or tile shaders, no indirect command buffers, no counters (`counterSets` is nil), no capture (`MTLCaptureErrorNotSupported`). Buffers are at
most 256 MB, textures 16384 wide, samples 1, 2 or 4. Asking for more ends the app, as the validation of a device that is not Apple's newest does.

## The parts

| File | What it is |
|---|---|
| `gpu.h` | the interface of the engine: plain C, nothing of Objective-C, tested on Linux itself by `tests/metal/run.sh` |
| `gpu_format.c`, `gpu_sample.c` | pixel formats, vertex formats, textures, samplers |
| `gpu_run.c` | programs and their executor |
| `gpu_draw.c` | vertices, triangles, lines, points, depth, stencil, blending, several samples, resolving, mipmaps; and groups of threads |
| `gpu_msl.c` | the Metal Shading Language, from text to a program |
| `gpu_llvm.c` | LLVM's bitcode, from a module to a program |
| `MTLDevice.m`, `MTLDescriptors.m`, `MTLCommands.m`, `MTLShaders.m` | the framework: resources, descriptors, encoders, pipelines and reflection |
| `CAMetalLayer.m`, `CVMetalTexture.m`, `MetalKit.m` | drawables and the way into the runner's picture, textures over pixel buffers, `MTKView`, `MTKTextureLoader` |

**A program** is a list of simple operations on columns. A column has one 32-bit value for every lane: every vertex, pixel or thread of a batch. An
operation does the same to all lanes, so that its loop becomes vector instructions of this processor. Lanes that go different ways are kept apart
by the number of the block that each wants next, and the lowest block runs first, so that they meet again. There is no machine code made at run time
and no library for it: LLVM's own would be 50 MB or more in the image, and the whole engine here is 0.4 MB. What an operation costs is about
one indirect jump for 64 lanes, not for each.

**Memory** that a shader reaches is checked: outside of the buffers of the app, a read gives 0 and a write is dropped, and a gap says so once. A
shader that comes to no end is stopped after 5 seconds a batch, and its command buffer fails with `MTLCommandBufferErrorTimeout`.

**Commands** are kept as blocks and run on a queue of their own, in the order in which the buffers were enqueued, with their handlers, errors and
events. A buffer waits 10 seconds for an event at most. What a command mentions is retained until it has run.

**Presenting**: a `CAMetalLayer` has up to three textures. When the command buffer that presents one has run, its pixels become the layer's
contents, at most 60 times a second. `nextDrawable` waits one second and gives nil then, as documented.

## Shaders

*As text*: `gpu_msl.c` is written from Apple's published specification of the language. It has the preprocessor, scalars, vectors, matrices, structs,
arrays, pointers, references, functions, templates' uses in the library (`texture2d<float>`), function constants, argument buffers, atomics, barriers
and threadgroup memory, and the mathematics, geometry, integer, texture and derivative functions. Not: templates, classes and lambdas of the app's
own, tessellation, mesh, tile and ray tracing, imageblocks, `long` atomics, printing. What it does not know is a compile error with its line, as
`MTLLibraryErrorCompileFailure`, and a gap.

*Compiled*: a `.metallib` holds LLVM's bitcode in a container of Apple's. The bitcode is LLVM's published format, and `gpu_llvm.c` reads it, wherever
in a file it stands: types with and without typed pointers, constants, global tables, functions, metadata, and all instructions that code for such a
processor has. Calls are put in place, the blocks are put into the order that the executor wants, and phis become copies. What it refuses it
names: 64-bit floating point, integers of odd widths above 32 bits, vectors of addresses, indirect calls, recursion, variables
of threadgroup memory outside of functions. Pointers with types are read as described and not tested: clang 18 cannot write them.
It is checked against clang: 22 functions, compiled at four levels for a phone's processor, have to give on 64 lanes what the same functions
give when they are compiled for this machine, and hundreds of damaged files have to end in an answer.

**What is missing between the two** is what Apple adds to LLVM: which metadata say that an argument is `[[position]]` or `[[buffer(1)]]`, and what the
functions are called that sample a texture or take a sine. That is not published, and is learnt here only from files that our own Xcode builds make from
shaders of our own: `swift/fixtures/CheckShaders` and `CheckEffects` were written for it, a small function for each thing. They are built by
`.github/workflows/ios-swift-fixtures.yml` and have not been so far. With them the work that remains is a table of names in a file beside
`gpu_llvm.c`, over the hook for functions from outside (`LlOutside`) and `apxl_node` for the metadata; the executor and the
rasteriser do not change, as shaders from text use them already.

**SwiftUI's shader effects** (`colorEffect`, `distortionEffect`, `layerEffect`, a shader as a style) are the next to use this. Their functions come from the app's
`default.metallib` too, so that they wait for the same table; then each is a compute dispatch over the layer's pixels. Today they are left out with a gap.

## What it costs an app

An app that does not use Metal: the library is larger, and nothing of this runs before the first call. `ApksimKit.dylib`
grew from 10.90 to 11.78 MB. Ten launches with each library in turn, under emulation: for a small Swift app the fastest first frame 449 and 451 ms (medians 458
and 490, on a busy machine), processor time 0.47 and 0.48 s, resident memory 62.9 and 63.5 MB; for an app of Foundation and UIKit without a window 0.33 s both, and
37.3 and 38.0 MB. So the start is the same within the noise, and 0.6 MB more is resident.

Speed was only measured under emulation (QEMU on x86-64), where it is slow: a small view is redrawn a few dozen times a second. A game's scene in full
resolution will not be 60 pictures a second on a processor. This is for tests, which want the right picture, not a fast one.

## Guessed (UNDOCUMENTED)

- The texts of `MTLCommandBufferEncoderInfoErrorKey`, of the options and errors of `MTKTextureLoader`, and of the keys of `CVMetalTextureCache`.
- The domain and the code of a pipeline's error (`AGXMetalSoftware`, 3), and what errors say: a device's come from its driver.
- That `MTKTextureLoader` gives `rgba8Unorm`, or `rgba8Unorm_srgb` when the option for sRGB is not given.
- That a `CAMetalLayer` is opaque from the start. `presentsWithTransaction` changes nothing, and `colorspace` is kept and not used.
- `gpuAddress` is the address in this process, `gpuResourceID` a small number. An argument buffer is laid out as the C struct would be, 8 bytes for each resource.
- Halves are calculated as floats and rounded when they are stored.
- The numbers of the enumerations are from the reference of .NET for iOS (learn.microsoft.com), which prints them; Apple's pages have only the names.
  `swift/fixtures/MetalNumbers` prints those of Xcode, to compare once it was built.

## Missing, and said when an app meets it

Compiled shaders (above); reading compressed textures in a shader (they are stored and copied; ASTC, ETC2, EAC, PVRTC and BC are not decoded); files of the kind
PVR, KTX, ASTC and DDS in `MTKTextureLoader`; `MTKMesh` and everything of Model I/O; Metal Performance Shaders; indirect command buffers, tile, mesh and
object functions, ray tracing, binary archives, dynamic libraries, sparse textures and heaps, pipelines in argument buffers, a stage-in region
that does not begin at 0, textures shared with other processes, IOSurfaces, Metal 4.

## Checks

- `tests/metal/run.sh`: the engine on this machine, a few seconds (`SANITIZE=1` for the address and undefined behaviour checks, `ROUNDS=20000` for
  more damaged files).
- `apps/CheckMetal`: the framework from Objective-C: that every method of its protocols is there, descriptors, resources, order, events, errors,
  drawing, computing, textures from pictures, and the pixels of an `MTKView` and of a `CAMetalLayer` in the runner's picture.
- `swift/fixtures/CheckShaders`: the same from Swift, with 23 shaders compared against sums in Swift. Built here it takes the shaders' text along.
- Published apps, with the runner's sandbox: klit (Flutter) ended when its engine was told that there is no Metal ("may only be unavailable on simulators"), and
  still does with `--ios-metal off`; with the device it goes on to the start of the Dart VM and ends there, saying that its snapshot is invalid (not looked into). Its shaders are compiled
  ones, so that it would need the table of names next. Delta, CasaNative and WizardChat do on their first pages what they did before.
