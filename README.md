# Project Zomboid + Viewpoint on macOS

This repository lets Project Zomboid (build 42) run the Viewpoint first-person mod on Apple-silicon Macs. It does this with MooGL, an OpenGL 4.6 library for Metal. There are two ways to install it:

- **Steam Workshop (recommended).** Subscribe to the MooGL item and set one launch option. No build tools, no scripts, and nothing in the game's folder changes except ZombieBuddy's own jar. See [Install from the Steam Workshop](#install-from-the-steam-workshop).
- **Manual install.** Run `install.sh`, which installs MooGL's libraries and points the game's launcher at them. It either builds the libraries from source (Xcode and CMake needed) or uses the prebuilt ones from a [GitHub release](https://github.com/awkay/project-zomboid-viewpoint-macos/releases). See [Manual install](#manual-install).

Use one route, not both. If you used the manual install before, see [Switching to the Workshop item](#switching-to-the-workshop-item).

## The problem

- Project Zomboid draws with OpenGL. Apple stopped developing its OpenGL at version 4.1 and has deprecated it. The context the game gets is OpenGL 2.1.
- Viewpoint needs OpenGL 4.3 or newer. On a Mac it cannot run on Apple's OpenGL.

## The fix, in short

- MooGL is an open-source library that implements OpenGL 4.6 on top of Metal, Apple's current graphics system.
- The game is written in Java and reaches OpenGL through a library called LWJGL. LWJGL can be told, with two Java system properties, to load a different OpenGL library and a different window library (GLFW):

  ```
  -Dorg.lwjgl.opengl.libname=<path>/libmoogl.dylib
  -Dorg.lwjgl.glfw.libname=<path>/libglfw.dylib
  ```

- The two routes differ only in who sets those properties:
  - **Workshop:** a small signed Java loader in the MooGL item sets them. ZombieBuddy runs the loader at Java startup, before the game opens its window, because the item asks to be *preloaded*.
  - **Manual:** `install.sh` writes them into the game's `Info.plist`, which the game's launcher passes to Java. The original is backed up as `Info.plist.orig`.

## Install from the Steam Workshop

### Requirements

- A Mac with Apple silicon (arm64). The libraries are built for macOS 13 and later; they have been tested only on macOS 27, on an M1 Pro.
- Project Zomboid build 42 from Steam. The item accepts 42.22 and later, with no upper limit, and was tested with 42.22.2.
- Workshop subscriptions to [ZombieBuddy](https://steamcommunity.com/sharedfiles/filedetails/?id=3619862853), [Viewpoint](https://steamcommunity.com/sharedfiles/filedetails/?id=3809306528) and [MooGL](https://steamcommunity.com/sharedfiles/filedetails/?id=3854597699).

### Steps

1. Subscribe to ZombieBuddy, Viewpoint and MooGL, and let Steam download them.
2. Install ZombieBuddy as a Java agent, as its macOS instructions describe. First copy its jar into the game:

   ```
   cp ~/Library/Application\ Support/Steam/steamapps/workshop/content/108600/3619862853/mods/ZombieBuddy/libs/ZombieBuddy.jar \
      ~/Library/Application\ Support/Steam/steamapps/common/ProjectZomboid/Project\ Zomboid.app/Contents/Java/
   ```

   Then, in Steam, open Project Zomboid's Properties and set its launch options to:

   ```
   -javaagent:ZombieBuddy.jar=frontend=swing --
   ```

   `frontend=swing` makes ZombieBuddy show its approval dialog in a window of its own. On a fresh install the in-game dialog works, so it is probably not needed; keep it if the dialog ever stays black. It does no harm either way.
3. Start the game. In the game's mod list, enable ZombieBuddy, MooGL and Viewpoint.
4. ZombieBuddy asks whether to load MooGL's Java code. Approve it and tick "remember". This launch still runs on Apple's OpenGL, so Viewpoint may crash the game at the main menu. That is expected.
5. Start the game again. MooGL is now active, and it stays active as long as MooGL is in the mod list.

To check that it worked, look in `~/Zomboid/console.txt` for `OpenGL version: 4.6.0 Compatibility Profile MooGL`.

### How the Workshop item works

| File in the item | What it is |
| --- | --- |
| `mods/MooGL/42/mod.info` | Requires ZombieBuddy 2.3.4 or later, names the loader jar and asks for preloading (`javaPreload=true`) |
| `mods/MooGL/42/media/java/MooGLLoader.jar` | The loader. Its source is `workshop/loader/` |
| `mods/MooGL/42/media/java/MooGLLoader.jar.zbs` | ZombieBuddy's signature for the jar |
| `mods/MooGL/libs/libmoogl.dylib`, `libglfw.dylib` | MooGL and its GLFW, built from `awkay/MooGL` |
| `mods/MooGL/LICENSES/`, `VERSION` | Licences of everything in the libraries, and the MooGL commit and checksums |

- ZombieBuddy preloads only a jar that is signed and asks for it in both `mod.info` and its manifest. You approve it once; from then on ZombieBuddy runs it at Java startup, before mod loading.
- The loader does nothing unless the Mac is Apple silicon. It finds the two libraries in the item's `libs/` folder and checks their SHA-256 against the values built into the signed jar. If they match, it sets the two LWJGL properties and prints one `[MooGLLoader]` line. If either does not match, it sets nothing and the game runs on Apple's OpenGL.
- If either property is already set, for example by the manual install's `Info.plist` options, the loader keeps that value.
- The jar is signed with the uploader's key. ZombieBuddy checks the signature against the key published on the uploader's Steam profile, and checks that the signer is the Workshop uploader.
- When the item updates, ZombieBuddy asks again only if the jar changed and you did not choose to trust the author.

### Switching to the Workshop item

The manual install's `Info.plist` options win over the Workshop loader, so the game keeps loading the libraries from `~/.local/lib/moogl-dev`. To use the Workshop item's libraries instead, run `./uninstall.sh`. It also removes `ZombieBuddy.jar` from the game, so repeat step 2 above afterwards.

### Removing the Workshop item

Disable MooGL in the mod list, or unsubscribe. ZombieBuddy stops preloading it once it is gone from the mod list. You can remove the launch option and ZombieBuddy's jar as ZombieBuddy's own uninstall instructions describe.

## Manual install

### Requirements

- A Mac with Apple silicon (arm64). Developed and tested on an M1 Pro.
- Project Zomboid build 42 from Steam. Tested with 42.22.2.
- To build from source: Xcode 26 or later, CMake and git. If CMake is missing, run `brew install cmake`. Not needed with the prebuilt libraries.
- Steam Workshop subscriptions to ZombieBuddy (item 3619862853) and Viewpoint (item 3809306528).

### Install, building from source

```
git clone https://github.com/awkay/project-zomboid-viewpoint-macos.git
cd project-zomboid-viewpoint-macos
./install.sh
```

The first build takes several minutes.

### Install, with the prebuilt libraries

Download the two libraries and their checksums from the latest release with `curl` or `gh`, not with a browser: a browser marks downloads with macOS's quarantine flag, and the game then cannot load them. `install.sh` stops and tells you if it finds that flag.

```
git clone https://github.com/awkay/project-zomboid-viewpoint-macos.git
cd project-zomboid-viewpoint-macos
mkdir -p prebuilt
for f in libmoogl.dylib libglfw.dylib SHA256SUMS.txt; do
    curl -fL -o "prebuilt/$f" "https://github.com/awkay/project-zomboid-viewpoint-macos/releases/latest/download/$f"
done
MOOGL_PREBUILT_DIR=prebuilt ./install.sh
```

With `MOOGL_PREBUILT_DIR` set, `install.sh` checks the libraries against `SHA256SUMS.txt` and installs them instead of building.

### What install.sh does

Subscribe to ZombieBuddy and Viewpoint in the Steam Workshop before you run `install.sh`, or run it again after Steam has downloaded them.

1. Checks that the Mac is arm64 and that the tools it needs are installed.
2. Finds the game. The default is `~/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app`.
3. Stops if the game is running. Quit the game first.
4. Builds the libraries: fetches the MooGL source with `git submodule update --init MooGL`, builds its dependencies with `tools/build_deps.sh`, then builds `libmoogl.dylib` and `libglfw.dylib`. With `MOOGL_PREBUILT_DIR` it instead checks the downloaded libraries.
5. Copies the two libraries to `~/.local/lib/moogl-dev/`.
6. Backs up the game's `Info.plist` to `Info.plist.orig`, then adds the two library options to `JVMOptions`.
7. Copies `ZombieBuddy.jar` from the Steam Workshop into the game's `Contents/Java` folder. If the Workshop item is not downloaded yet, it says so and you run `install.sh` again later.
8. Prints a summary.

You can change these with environment variables:

- `PZ_APP`: the path to `Project Zomboid.app`, if the game is not in the Steam default place.
- `MOOGL_PREFIX`: the directory for the two libraries. The default is `~/.local/lib/moogl-dev`.
- `MOOGL_PREBUILT_DIR`: a directory holding the two prebuilt libraries (and optionally `SHA256SUMS.txt`) to install instead of building.

For example: `PZ_APP="/Volumes/Games/Project Zomboid.app" ./install.sh`

### Run

```
./run.sh
```

`run.sh` starts the game with ZombieBuddy passed to Java as an agent. Steam's Play button does not pass it unless you set the launch option described in the Workshop steps.

### After a game update

Steam updates, and "Verify integrity of game files", restore the original `Info.plist` and may remove `ZombieBuddy.jar`. Run `./install.sh` again. It skips the work already done as far as the build tools allow.

### Updating

```
git pull && git submodule update --init MooGL && ./install.sh
```

With prebuilt libraries, download the new release's files and run `MOOGL_PREBUILT_DIR=prebuilt ./install.sh` again.

### Uninstall

```
./uninstall.sh
```

It does the following:

- Restores the game's `Info.plist` from `Info.plist.orig` and deletes the backup.
- Removes `ZombieBuddy.jar` from the game.
- Removes `libmoogl.dylib` and `libglfw.dylib` from the install directory, then removes the directory if it is empty.

It refuses to run while the game is open. It does not delete MooGL's shader cache. To clear the cache, delete `~/Library/Caches/MooGL` by hand.

## How a frame gets drawn

In simple terms:

1. The game and the mod call OpenGL functions.
2. MooGL turns each call into Metal work for the graphics chip.

Shaders are small programs that run on the graphics chip. The game and the mod write them in GLSL. MooGL translates each one in four steps:

GLSL -> glslang -> SPIR-V (a neutral intermediate form) -> SPIRV-Cross -> Metal Shading Language -> Apple's Metal compiler

Translated shaders are cached in `~/Library/Caches/MooGL`. Because of this, the first launch after installing takes roughly half a minute longer than later launches. The cache starts over whenever MooGL changes.

## What is in this repository

| Path | What it is |
| --- | --- |
| `MooGL/` | Git submodule: MooGL from https://github.com/awkay/MooGL, branch `main` |
| `install.sh` | Builds (or takes prebuilt) and installs the libraries, and patches the game's settings |
| `run.sh` | Starts the game the way Viewpoint needs |
| `uninstall.sh` | Reverses the install |
| `workshop/make-workshop-item.sh` | Builds the Workshop item, its `steamcmd` upload file and the release assets |
| `workshop/loader/` | Source of the loader jar (Gradle, Java 17) |
| `workshop/item/` | The item's `mod.info`, `workshop.txt` (title, description, item id) and logo |
| `workshop/LICENSES/` | Licence texts shipped with the libraries |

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

## Building and uploading the Workshop item

For the maintainer. This needs everything the build from source needs, plus a ZombieBuddy signing key (see ZombieBuddy's `doc/ModSigning.md`) named in `~/.gradle/gradle.properties` as `zbsSteamID64` and `zbsPrivateKeyFile`, and `steamcmd` (`brew install --cask steamcmd`).

```
workshop/make-workshop-item.sh
steamcmd +login <steam login> +workshop_build_item "$PWD/workshop/build/upload.vdf" +quit
```

The script:

1. Builds both libraries for macOS 13.0 (`MACOSX_DEPLOYMENT_TARGET` overrides it) and stops if either says otherwise.
2. Builds the loader with the libraries' SHA-256 values inside it, and signs it.
3. Assembles the item in `workshop/build/Workshop/MooGL/`, the folder layout the game's own uploader uses. Copying that folder to `~/Zomboid/Workshop/MooGL/` lets the game load it as a local mod for testing.
4. Writes `workshop/build/upload.vdf` for `steamcmd`, with the item id from `workshop/item/workshop.txt`.
5. Writes the release assets to `workshop/build/release/`: both libraries, `MooGL-mod.zip` and `SHA256SUMS.txt`.

`--no-build` reuses the libraries already in `MooGL/build`.

The game's own Workshop uploader refuses `.dylib` files, which is why the item is uploaded with `steamcmd`. The item states openly that it ships two native libraries.

`steamcmd` cannot set tags. `workshop/set-tags.py 3854597699 "Build 42" Framework` sets them, and nothing else, through the running Steam client. It replaces all existing tags; the allowed ones are in the game's `media/WorkshopTags.txt`.

## Troubleshooting and diagnostics

Set these variables in front of `./run.sh`. For example: `MTL_HUD_ENABLED=1 ./run.sh`.

- `MTL_HUD_ENABLED=1` shows Apple's Metal overlay with frames per second and GPU time.
- `MGL_BUILD_TIMES=1` prints at exit how long shader building took.
- `MGL_DEBUG_FRAMES=2` prints every 2 seconds what one frame did (its clears, draws and blits).
- `MGL_SHADER_CACHE=0` turns the shader cache off.

The game's own log is `~/Zomboid/console.txt`. With the Workshop item, the loader's `[MooGLLoader]` line goes to the game's standard output, not to that log.

## Known issues

- At full resolution the game is limited by the graphics chip on an M1 Pro (20–23 fps there). Resolution scaling in the game's settings is the practical way to a higher frame rate.
- Only tested on one machine, an M1 Pro on macOS 27.
- Workshop route: the first launch after subscribing runs on Apple's OpenGL, and Viewpoint crashes the game at the main menu there. The second launch runs on MooGL.
- Workshop route: tested by starting the game's launcher with the same Java options as the Steam launch option. Starting it with Steam's Play button has not been tested yet.
- ZombieBuddy's in-game approval dialog has been seen to stay black while MooGL is active (not on a fresh install). If it does, use `frontend=swing` as shown above.

## Credits and licences

MooGL began as MGL by Michael Larson, was developed as MooGL by Bryan Haley and contributors, and is continued in https://github.com/awkay/MooGL. It is licensed under the Apache License 2.0. glslang, SPIRV-Cross, SPIRV-Tools and SPIRV-Headers are Khronos Group projects under their own licences, and GLFW is under the zlib licence; their texts are in `workshop/LICENSES/` and ship with the libraries. Viewpoint, ZombieBuddy and Project Zomboid belong to their authors. The Indie Stone makes the game.

This repository contains scripts, documentation and the loader's source. The prebuilt libraries are published only as release assets and in the Workshop item, each with the licence texts. Each submodule carries its own licence.
