# Metal and MetalKit in software

What an app gets from `import Metal` and `import MetalKit` here, how it works, what it costs, what is guessed and what is missing. There is no
graphics processor in the container, so this is one: a device that runs its commands on the machine's own processor.

## When an app gets a device

`MTLCreateSystemDefaultDevice()` gives one, **unless the app brings compiled shaders of a kind that cannot be run**: every function in every
`*.metallib` of its bundle has a kind in the container, and so far only visible (`[[stitchable]]`) ones are known. Then it answers nil, and a gap
names the function and the file.

Why: an app that gets a device goes on, makes its library, asks for a function that it does not get, and most such apps end there (`try!`, a fatal
error in an engine). With nil it takes the way that it has for a device without Metal. An app without compiled shaders only clears and copies, or
brings its shaders as text (`makeLibrary(source:)`), and both work. What a function of a known kind lacks is said by name when the app asks for it.
The runner's option `--ios-metal on|off` decides otherwise. SwiftUI's effects do not need a device and run in any case.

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
| `gpu_air.c` | compiled libraries (`.metallib`): the container, and what compiled shaders call |
| `MTLDevice.m`, `MTLDescriptors.m`, `MTLCommands.m`, `MTLShaders.m` | the framework: resources, descriptors, encoders, pipelines and reflection |
| `CAMetalLayer.m`, `CVMetalTexture.m`, `MetalKit.m` | drawables and the way into the runner's picture, textures over pixel buffers, `MTKView`, `MTKTextureLoader` |
| `Effects.m` | SwiftUI's shaders over the pixels of a layer |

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
of threadgroup memory outside of functions.
It is checked against clang: 22 functions, compiled at four levels for a phone's processor, have to give on 64 lanes what the same functions
give when they are compiled for this machine, and hundreds of damaged files have to end in an answer.

What Apple adds to LLVM is not published: the container, which metadata say what an argument is, what the functions are called that sample a texture or
take a sine. It is **learnt only from files that our own Xcode builds made of our own shaders** (`swift/fixtures`), and `gpu_air.c` has it. Known so
far, from `CheckEffects` as Xcode 16.4, 26.3 and 27.2 made it:

- the list of functions in the container, with name, kind and place of the module, one module for each function;
- the metadata of visible functions (`air.visible`) and of their arguments;
- how names are made: `air.`, `fast_` or not, a function of the language's library, and types (`air.fast_clamp.v2f32`, `air.clamp.s.i32`). So the name leads to the
  function that `gpu_msl.c` has for shaders from text, and all of those are there at once. Only the names that were seen are tested, and a name that leads nowhere is
  a gap with that name. Conversions (`air.convert.f.f32.s.i32`) are apart;
- `air.sample_texture_2d` with an offset and nothing else, and the bits of one sampler, that of SwiftUI's layers.

**Not yet known**, as no file was there to learn it from: vertex, fragment and kernel functions, function constants, the other methods of textures, the
other samplers, atomics and barriers. `ShaderMaths`, `ShaderTextures`, `ShaderSamplers`, `ShaderBorders`, `ShaderStages` and `CheckShaders` in
`swift/fixtures` have a small shader for each. The executor and the rasteriser do them all for shaders from text already.

An app that `build.py` makes here has the text of its shaders in `default.metallib`, as Apple's compiler is not there; a library that does not start as a
compiled one is taken for text.

## SwiftUI's shaders

`colorEffect`, `distortionEffect`, `layerEffect` (on a view and in a `visualEffect`), a `Shader` as a style and `Shader.compile(as:)`. SwiftUI describes the
effect (`swift/SwiftUI/Draw/Shader.swift`), `Effects.m` finds the function, and QuartzCore's renderer gives it the pixels of the layer and all in it
(`ApxPictureFilter`). The function runs for the middle of each pixel, with the place in points, and colours premultiplied in sRGB's own curve. A
layer comes as Xcode's functions take it: the texture, two columns and an origin that lead from points to it, and the box that a place is kept in.
From the documentation: the arguments in front, what `maxSampleOffset` allows, and that a layer is sampled with a mixture of neighbours.

UNDOCUMENTED here: that an effect also runs for clear pixels of the view's rectangle; that a shader cannot give more colour than alpha (such light is cut);
that arguments jump when they change in an animation; the names `_float2`, `_float3`, `_float4` that apps may call (`_float` was seen). What is
outside of the screen or of a clip around the view is clear for `layer.sample`. `dithersColor` is a gap. A shader that is not there, or whose
arguments do not fit, leaves the view as it is and a style clear, with a gap.

## What it costs an app

Metal and MetalKit are a library of their own, `build/Metal.dylib` (1 MB). The runner loads it when an app imports one of its symbols, or somebody asks for one by
name (`dlsym`, a class in a storyboard, SwiftUI for its first shader), and not because the app links it, as many Swift apps do that have no use for it
(`metal_wanted` in `runtime/macho.c`). `ApksimKit.dylib` has the 10.90 MB again that it had before.

Twelve launches with one library and with two in turn, under emulation: the start is the same within the noise, and so is almost the resident
memory: a small Swift app 63.3 and 63.2 MB (0.16 MB less of it written to), an app of UIKit without a window 37.7 and 37.9, Todo 110.8 and 110.9. The 0.6 MB that an
earlier measurement gave to Metal were not seen again.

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

Compiled vertex, fragment and kernel functions (above); reading compressed textures in a shader (they are stored and copied; ASTC, ETC2, EAC, PVRTC and BC are not decoded); files of the kind
PVR, KTX, ASTC and DDS in `MTKTextureLoader`; `MTKMesh` and everything of Model I/O; Metal Performance Shaders; indirect command buffers, tile, mesh and
object functions, ray tracing, binary archives, dynamic libraries, sparse textures and heaps, pipelines in argument buffers, a stage-in region
that does not begin at 0, textures shared with other processes, IOSurfaces, Metal 4.

## Checks

- `tests/metal/run.sh`: the engine on this machine, a few seconds (`SANITIZE=1` for the address and undefined behaviour checks, `ROUNDS=20000` for
  more damaged files).
- With `XCODE_FIXTURES` set to a folder of packages that Xcode made, `tests/metal/run.sh` runs their compiled functions against sums in C, and hundreds of damaged
  copies. It says so when there are none.
- `swift/fixtures/CheckEffects` and `CheckShaderArguments`: each kind of effect and of argument, by the colours in the runner's picture. Packages of Xcode's in
  `build/swift-fixtures` go through the same check.
- `apps/CheckMetal`: the framework from Objective-C: that every method of its protocols is there, descriptors, resources, order, events, errors,
  drawing, computing, textures from pictures, and the pixels of an `MTKView` and of a `CAMetalLayer` in the runner's picture.
- `swift/fixtures/CheckShaders`: the same from Swift, with 23 shaders compared against sums in Swift. Built here it takes the shaders' text along.
- Published apps, with the runner's sandbox: klit (Flutter) ended when its engine was told that there is no Metal ("may only be unavailable on simulators"), and
  still does with `--ios-metal off`; with the device it goes on to the start of the Dart VM and ends there, saying that its snapshot is invalid (not looked into). Its shaders are compiled
  ones, so that it would need the table of names next. Delta, CasaNative and WizardChat do on their first pages what they did before.
