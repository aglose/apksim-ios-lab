# Plugins of the Linux iOS runner

What is large, has a licence question of its own or needs updates of its own is not in the base image. It is a plugin: a folder that the
user adds and switches on. The idea, the words and the descriptor follow Android's (`examples/service-plugin/` and issue 1051 of apksim);
a plugin there is a JAR, here a folder with a native library or a program.

    plugins/opengl/
      apksim-plugin.properties      api=1  id=opengl  platform=ios-linux  arch=arm64  provides=opengles  library=lib/libOSMesa.so.8
      LICENSES/                     of everything that is in it
      lib/  bin/                    what it brings, with every library that the base image lacks

Rules, the same as on Android:
1. **The base image gets nothing for it**: no library, no package. It says what is missing, and which plugin has it:
   `gap: OpenGL ES (the plugin "opengl" is not there: PLUGINS.md)`.
2. **Nothing is looked for in an ordinary launch.** No folder is scanned. A plugin is named: `--plugin opengl` (a folder of that name in `plugins/`
   beside the runner), `--plugin /a/folder`, or `APKSIM_IOS_PLUGINS=opengl,web`, which the Dockerfile that adds one sets. The option can be repeated.
3. **Checked before the app starts**: a descriptor that is not there, another `api`, `platform` or `arch`, an id that is not
   `[a-z][a-z0-9.-]*`, one id or one capability twice, a file that is not there or lies outside the folder: one sentence and status 2.
4. **Opened at the first use**, by capability (`provides`). An app that does not use it pays nothing.
5. **It is trusted code.** `library=` is opened in the runner's process. `helper=` is a program of its own, for what reads other people's content
   (web pages): it talks over a socket, gets no more rights than it needs, and its end is not the app's end. `apksim serve` and beam do not take
   `--plugin` from a visitor.
6. **`api`** is the version of what the runner calls: a number of its own per capability in the header `runtime/plugin.h`. A plugin made for
   another one is refused by name.

To add one, build its image and copy it:

    FROM apksim-ios-linux
    COPY --from=apksim-ios-plugin-opengl / /opt/apksim-ios-linux/plugins/
    ENV APKSIM_IOS_PLUGINS=opengl

| Plugin | Capability | Form | Holds |
|---|---|---|---|
| `opengl` | `opengles` | library | Mesa's software renderer (187 MB on Ubuntu 24.04 with LLVM) |
| `video` | `media-decoder` | library | FFmpeg's decoders, chosen when it is built: `VIDEO_DECODERS`, `AUDIO_DECODERS`, as for the Android image |
| `web` | `web-engine` | helper | WPE WebKit, unmodified |
