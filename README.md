# Project Zomboid + Viewpoint on macOS

This repository is a build-and-install wrapper. It lets Project Zomboid (build 42) run the Viewpoint first-person mod on Apple-silicon Macs. It builds the graphics libraries the game needs, installs them, and changes one settings file in the game so that it uses them. You run three scripts: `install.sh`, `run.sh` and `uninstall.sh`.

## The problem

- Project Zomboid draws with OpenGL. Apple stopped developing its OpenGL at version 4.1 and has deprecated it.
- Viewpoint needs OpenGL 4.3 or newer. On a Mac it cannot run on Apple's OpenGL.

## The fix, in short

- MooGL is an open-source library that implements OpenGL 4.6 on top of Metal, Apple's current graphics system.
- The game is written in Java and reaches OpenGL through a library called LWJGL. LWJGL can be told, with two Java options, to load a different OpenGL library and a different window library (GLFW). `install.sh` adds those two options to the game's `Info.plist`, so the game loads MooGL instead of Apple's OpenGL. The options look like this, with the full path of your install written in:

  ```
  -Dorg.lwjgl.opengl.libname=~/.local/lib/moogl-dev/libmoogl.dylib
  -Dorg.lwjgl.glfw.libname=~/.local/lib/moogl-dev/libglfw.dylib
  ```

- Nothing in the game's own files is replaced except that settings file. The original is backed up as `Info.plist.orig`.

## How a frame gets drawn

In simple terms:

1. The game and the mod call OpenGL functions.
2. MooGL turns each call into Metal work for the graphics chip.

Shaders are small programs that run on the graphics chip. The game and the mod write them in GLSL. MooGL translates each one in four steps:

GLSL -> glslang -> SPIR-V (a neutral intermediate form) -> SPIRV-Cross -> Metal Shading Language -> Apple's Metal compiler

Translated shaders are cached in `~/Library/Caches/MooGL`. Because of this, the first launch after installing takes roughly half a minute longer than later launches. The cache starts over whenever MooGL is rebuilt.

## What is in this repository

| Path | What it is |
| --- | --- |
| `MooGL/` | Git submodule: MooGL from https://github.com/awkay/MooGL, branch `main` |
| `install.sh` | Builds and installs the libraries and patches the game's settings |
| `run.sh` | Starts the game the way Viewpoint needs |
| `uninstall.sh` | Reverses the install |

Four forks are involved, each on its `main` branch. This repository names only MooGL; the other three come in through MooGL's own `.gitmodules`, so you do not fetch them yourself:

- MooGL: https://github.com/awkay/MooGL, branch `main`. It began as a fork of https://github.com/BryanHaley/MooGL and is now maintained as its own line, continuing that work.
- glslang: https://github.com/awkay/glslang, branch `main`. It is a fork of BryanHaley/glslang, which is itself a fork of KhronosGroup/glslang. It is a nested submodule of MooGL, at `MooGL/submodules/glslang`.
- SPIRV-Cross: https://github.com/awkay/SPIRV-Cross, branch `main`. It is a fork of BryanHaley/SPIRV-Cross, which is itself a fork of KhronosGroup/SPIRV-Cross. It is a nested submodule of MooGL, at `MooGL/submodules/SPIRV-Cross`.
- GLFW: https://github.com/awkay/glfw, branch `main`. It is a fork of BryanHaley/glfw, which is itself a fork of glfw/glfw. It is a nested submodule of MooGL, at `MooGL/submodules/glfw`.

The forks exist because stock MooGL could not run the game with Viewpoint. awkay/MooGL changes the following:

- Compatibility contexts no longer report the forward-compatible flag. LWJGL then keeps the old OpenGL functions that the game calls. Without this the game crashed at startup.
- `glClear` accepts the old accumulation-buffer bit.
- Old-style GLSL (`texture2D`, `gl_FragColor` and similar names) is accepted in more shader versions, including when a shader is split across several source units.
- A shader may define its own function with the name of a built-in one.
- 192 texture units instead of 128, as desktop graphics drivers offer.
- Arrays of textures passed between shader functions translate correctly to Metal. This is the SPIRV-Cross fork.
- A shader stage made of several pieces can be linked more than once. This is the glslang fork.
- A shader program that is switched to in the middle of a render pass gets its own settings. Before this change the game's menus drew solid white in first person.
- Drawing with blending turned on into an integer-format target no longer crashes.

It also makes the game faster. Before these changes MooGL stopped and waited for the graphics chip several times in every frame:

- Writing new data into a buffer that a texture reads from no longer waits for everything drawn so far. Viewpoint does this many times a frame.
- Reading pixels back into a pixel buffer no longer waits. The bytes are fetched when the mod asks for them, usually a frame later.
- Setting a texture's filter to the value it already has no longer makes a new Metal sampler.

A second round of work cut the CPU time MooGL spends on each frame and the number of render passes:

- Small writes into a buffer go straight into memory when the graphics chip is not reading those bytes, instead of being queued as a separate copy that ends the render pass.
- Calls that set something to the value it already has, and uniform values that have not changed, cost nothing.
- Between draws, only the buffers, textures, samplers and settings that changed are sent to Metal, and the last render pipeline is reused when nothing it depends on changed.
- Clears are drawn into the pass that is already open instead of starting a new one.
- The finished frame is handed to the screen without an extra copy.

A review of everything that round touched fixed further bugs, each with a test. The one most visible in the game: a shader that reads a uniform block with no buffer bound now reads zeros from a stand-in buffer, where before the draw was skipped. The dark patches that showed on some furniture (sofas, for example) in first person have not been seen since.

In MooGL's benchmark of a frame shaped like Viewpoint's, the CPU time per frame fell by more than half and most render passes went away; the MooGL README has the measurements. On an M1 Pro the game runs at about 40 fps with the game's resolution scaling and 20–23 fps at full resolution. That is one machine, observed, not benchmarked.

The first part of this work, the fixes and the first three speed-ups above, was offered to BryanHaley/MooGL as two pull requests: [the fixes](https://github.com/BryanHaley/MooGL/pull/3) and [the speed-ups](https://github.com/BryanHaley/MooGL/pull/4). Both are still open. awkay/MooGL holds them and everything since.

## Requirements

- A Mac with Apple silicon (arm64). Developed and tested on an M1 Pro.
- Project Zomboid build 42 from Steam. Tested with 42.22.2.
- Xcode 26 or later, CMake and git. If CMake is missing, run `brew install cmake`.
- Steam Workshop subscriptions to ZombieBuddy (item 3619862853) and Viewpoint (item 3809306528).

## Install

```
git clone https://github.com/awkay/project-zomboid-viewpoint-macos.git
cd project-zomboid-viewpoint-macos
./install.sh
```

Subscribe to ZombieBuddy and Viewpoint in the Steam Workshop before you run `install.sh`, or run it again after Steam has downloaded them.

`install.sh` does this, in order:

1. Checks that the Mac is arm64 and that the tools it needs are installed.
2. Finds the game. The default is `~/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app`.
3. Stops if the game is running. Quit the game first.
4. Fetches the MooGL source with `git submodule update --init MooGL`.
5. Builds MooGL's dependencies with `tools/build_deps.sh`. This fetches and builds the libraries MooGL uses.
6. Builds `libmoogl.dylib` and `libglfw.dylib`.
7. Copies the two libraries to `~/.local/lib/moogl-dev/`.
8. Backs up the game's `Info.plist` to `Info.plist.orig`, then adds the two library options to `JVMOptions`.
9. Copies `ZombieBuddy.jar` from the Steam Workshop into the game's `Contents/Java` folder. If the Workshop item is not downloaded yet, it says so and you run `install.sh` again later.
10. Prints a summary.

You can change two locations with environment variables:

- `PZ_APP`: the path to `Project Zomboid.app`, if the game is not in the Steam default place.
- `MOOGL_PREFIX`: the directory for the two libraries. The default is `~/.local/lib/moogl-dev`.

For example: `PZ_APP="/Volumes/Games/Project Zomboid.app" ./install.sh`

The first build takes several minutes.

## Run

```
./run.sh
```

Do not start the game with Steam's Play button. ZombieBuddy has to be passed to Java as an agent. `run.sh` passes that option, and Steam's Play button does not.

## After a game update

Steam updates, and "Verify integrity of game files", restore the original `Info.plist` and may remove `ZombieBuddy.jar`. Run `./install.sh` again. It skips the work already done as far as the build tools allow.

## Updating

```
git pull && git submodule update --init MooGL && ./install.sh
```

## Uninstall

```
./uninstall.sh
```

It does the following:

- Restores the game's `Info.plist` from `Info.plist.orig` and deletes the backup.
- Removes `ZombieBuddy.jar` from the game.
- Removes `libmoogl.dylib` and `libglfw.dylib` from the install directory, then removes the directory if it is empty.

It refuses to run while the game is open. It does not delete MooGL's shader cache. To clear the cache, delete `~/Library/Caches/MooGL` by hand.

## Troubleshooting and diagnostics

Set these variables in front of `./run.sh`. For example: `MTL_HUD_ENABLED=1 ./run.sh`.

- `MTL_HUD_ENABLED=1` shows Apple's Metal overlay with frames per second and GPU time.
- `MGL_BUILD_TIMES=1` prints at exit how long shader building took.
- `MGL_DEBUG_FRAMES=2` prints every 2 seconds what one frame did (its clears, draws and blits).
- `MGL_SHADER_CACHE=0` turns the shader cache off.

The game's own log is `~/Zomboid/console.txt`.

## Known issues

- At full resolution the game is limited by the graphics chip on an M1 Pro (20–23 fps there). Resolution scaling in the game's settings is the practical way to a higher frame rate.
- Only tested on one machine.

## Credits and licences

MooGL began as MGL by Michael Larson, was developed as MooGL by Bryan Haley and contributors, and is continued in https://github.com/awkay/MooGL. It is licensed under the Apache License 2.0. glslang and SPIRV-Cross are Khronos Group projects under their own licences. Viewpoint, ZombieBuddy and Project Zomboid belong to their authors. The Indie Stone makes the game.

This repository contains only scripts and documentation. Each submodule carries its own licence.
