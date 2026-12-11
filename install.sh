#!/bin/bash
# Builds MooGL and GLFW for Apple silicon, installs the two libraries, and
# points Project Zomboid's launcher at them. Safe to run more than once.
#
# Environment overrides:
#   PZ_APP        path to "Project Zomboid.app"
#                 (default: the Steam install under ~/Library/Application Support)
#   MOOGL_PREFIX  directory that receives libmoogl.dylib and libglfw.dylib
#                 (default: ~/.local/lib/moogl-dev)
#   MOOGL_PREBUILT_DIR
#                 a directory holding libmoogl.dylib and libglfw.dylib from a
#                 GitHub release; install those instead of building (no Xcode
#                 or CMake needed). A SHA256SUMS.txt there is checked if present.

set -euo pipefail
# A CDPATH in the environment makes `cd` print paths and breaks tools/build_deps.sh
unset CDPATH

PLIST_BUDDY=/usr/libexec/PlistBuddy
REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
MOOGL_DIR="$REPO_ROOT/MooGL"
PZ_APP="${PZ_APP:-$HOME/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app}"
MOOGL_PREFIX="${MOOGL_PREFIX:-$HOME/.local/lib/moogl-dev}"
ZB_JAR_SRC="$HOME/Library/Application Support/Steam/steamapps/workshop/content/108600/3619862853/mods/ZombieBuddy/libs/ZombieBuddy.jar"
PLIST="$PZ_APP/Contents/Info.plist"

PLIST_STATUS="not patched"
ZB_STATUS="not copied"

echo "==> Checking this Mac"
if [ "$(uname -m)" != "arm64" ]; then
    echo "This script needs an Apple silicon (arm64) Mac. This machine reports: $(uname -m)" >&2
    exit 1
fi
PREBUILT="${MOOGL_PREBUILT_DIR:-}"
if [ -n "$PREBUILT" ]; then
    tools="plutil shasum"
else
    tools="git cmake make cc plutil"
fi
missing=""
for tool in $tools; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        missing="$missing $tool"
    fi
done
if [ ! -x "$PLIST_BUDDY" ]; then
    missing="$missing PlistBuddy"
fi
if [ -n "$missing" ]; then
    echo "Missing tools:$missing" >&2
    echo "Install Xcode (with its command line tools) and CMake, for example: brew install cmake" >&2
    exit 1
fi

echo "==> Locating the game"
if [ ! -f "$PLIST" ]; then
    echo "Project Zomboid was not found. Expected: $PLIST" >&2
    echo "Set PZ_APP to the path of 'Project Zomboid.app' and run again." >&2
    exit 1
fi
echo "    $PZ_APP"

echo "==> Checking that the game is not running"
if pgrep -f JavaAppLauncher >/dev/null 2>&1; then
    echo "Project Zomboid is running. Quit the game first, then run this again." >&2
    exit 1
fi

if [ -n "$PREBUILT" ]; then
    echo "==> Checking the prebuilt libraries in $PREBUILT"
    LIB_DIR="$(cd "$PREBUILT" && pwd)"
    for lib in libmoogl.dylib libglfw.dylib; do
        if [ ! -f "$LIB_DIR/$lib" ]; then
            echo "$LIB_DIR/$lib is missing. Download both libraries from the GitHub release." >&2
            exit 1
        fi
        if xattr -p com.apple.quarantine "$LIB_DIR/$lib" >/dev/null 2>&1; then
            echo "$LIB_DIR/$lib carries macOS's download quarantine, so the game could not load it." >&2
            echo "Download with curl or 'gh release download' instead of a browser, or remove the flag yourself:" >&2
            echo "    xattr -d com.apple.quarantine \"$LIB_DIR/$lib\"" >&2
            exit 1
        fi
    done
    if [ -f "$LIB_DIR/SHA256SUMS.txt" ]; then
        (cd "$LIB_DIR" && grep -E ' (libmoogl|libglfw)\.dylib$' SHA256SUMS.txt | shasum -a 256 -c -)
    else
        echo "    no SHA256SUMS.txt next to the libraries; checksums not verified"
    fi
else
    echo "==> Fetching the MooGL source"
    cd "$REPO_ROOT"
    git submodule update --init MooGL

    echo "==> Building MooGL dependencies (this takes several minutes the first time)"
    cd "$MOOGL_DIR"
    tools/build_deps.sh

    echo "==> Building libmoogl.dylib and libglfw.dylib"
    cd "$MOOGL_DIR"
    make -j"$(sysctl -n hw.ncpu)" build/libmoogl.dylib build/libglfw.dylib
    LIB_DIR="$MOOGL_DIR/build"
    for lib in "$LIB_DIR/libmoogl.dylib" "$LIB_DIR/libglfw.dylib"; do
        if [ ! -f "$lib" ]; then
            echo "Build finished but $lib is missing." >&2
            exit 1
        fi
    done
fi

echo "==> Installing the libraries to $MOOGL_PREFIX"
mkdir -p "$MOOGL_PREFIX"
MOOGL_PREFIX="$(cd "$MOOGL_PREFIX" && pwd)"
cp -f "$LIB_DIR/libmoogl.dylib" "$LIB_DIR/libglfw.dylib" "$MOOGL_PREFIX/"
echo "    $MOOGL_PREFIX/libmoogl.dylib"
echo "    $MOOGL_PREFIX/libglfw.dylib"

echo "==> Patching the game's launcher settings"
if [ ! -f "$PLIST.orig" ]; then
    cp "$PLIST" "$PLIST.orig"
    echo "    backed up Info.plist to Info.plist.orig"
fi
# JVMOptions is a top-level key in Info.plist: an array of strings.
if ! "$PLIST_BUDDY" -c "Print :JVMOptions" "$PLIST" >/dev/null 2>&1; then
    echo "Info.plist has no top-level JVMOptions array, so the launcher cannot be patched." >&2
    echo "The game may have changed. Nothing was modified after the backup." >&2
    exit 1
fi
# Count the entries: stop at the first index that PlistBuddy cannot print.
count=0
while "$PLIST_BUDDY" -c "Print :JVMOptions:$count" "$PLIST" >/dev/null 2>&1; do
    count=$((count + 1))
done
# Remove our old entries, highest index first so lower indexes do not shift.
i=$((count - 1))
while [ "$i" -ge 0 ]; do
    value="$("$PLIST_BUDDY" -c "Print :JVMOptions:$i" "$PLIST")"
    case "$value" in
        -Dorg.lwjgl.opengl.libname=*|-Dorg.lwjgl.glfw.libname=*)
            "$PLIST_BUDDY" -c "Delete :JVMOptions:$i" "$PLIST"
            ;;
    esac
    i=$((i - 1))
done
"$PLIST_BUDDY" -c "Add :JVMOptions: string \"-Dorg.lwjgl.opengl.libname=$MOOGL_PREFIX/libmoogl.dylib\"" "$PLIST"
"$PLIST_BUDDY" -c "Add :JVMOptions: string \"-Dorg.lwjgl.glfw.libname=$MOOGL_PREFIX/libglfw.dylib\"" "$PLIST"
plutil -lint "$PLIST" >/dev/null
PLIST_STATUS="patched"
echo "    added the OpenGL and GLFW library options to JVMOptions"

echo "==> Installing ZombieBuddy.jar"
if [ -f "$ZB_JAR_SRC" ]; then
    cp -f "$ZB_JAR_SRC" "$PZ_APP/Contents/Java/ZombieBuddy.jar"
    ZB_STATUS="copied"
    echo "    copied to $PZ_APP/Contents/Java/ZombieBuddy.jar"
else
    echo "    ZombieBuddy.jar was not found."
    echo "    Subscribe to ZombieBuddy (Workshop item 3619862853) and Viewpoint (Workshop item 3809306528)"
    echo "    in the Steam Workshop for Project Zomboid, let Steam download them, then run ./install.sh again."
fi

echo
echo "==> Summary"
echo "Libraries installed to: $MOOGL_PREFIX"
echo "Launcher settings (Info.plist): $PLIST_STATUS (original kept as Info.plist.orig)"
echo "ZombieBuddy.jar: $ZB_STATUS"
if [ "$ZB_STATUS" != "copied" ]; then
    echo "Still to do: subscribe to ZombieBuddy and Viewpoint in the Steam Workshop, then run ./install.sh again."
fi
echo "Start the game with: ./run.sh"
