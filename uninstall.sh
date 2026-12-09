#!/bin/bash
# Reverses install.sh. It:
#   - restores the game's Info.plist from Info.plist.orig and removes the backup
#   - removes ZombieBuddy.jar from the game's Java folder
#   - removes libmoogl.dylib and libglfw.dylib from the install directory,
#     then removes that directory if it is empty
#
# It does not remove the Steam Workshop items, the MooGL checkout in this
# repository, or the build products in MooGL/build.
#
# MooGL's shader cache is in ~/Library/Caches/MooGL. This script does not
# touch it. Delete that folder by hand if you want to clear it.
#
# Environment overrides:
#   PZ_APP        path to "Project Zomboid.app"
#   MOOGL_PREFIX  directory the libraries were installed to

set -euo pipefail

PZ_APP="${PZ_APP:-$HOME/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app}"
MOOGL_PREFIX="${MOOGL_PREFIX:-$HOME/.local/lib/moogl-dev}"
PLIST="$PZ_APP/Contents/Info.plist"
ZB_JAR="$PZ_APP/Contents/Java/ZombieBuddy.jar"

echo "==> Checking that the game is not running"
if pgrep -f JavaAppLauncher >/dev/null 2>&1; then
    echo "Project Zomboid is running. Quit the game first, then run this again." >&2
    exit 1
fi

echo "==> Restoring the game's launcher settings"
if [ -f "$PLIST.orig" ]; then
    cp -f "$PLIST.orig" "$PLIST"
    rm -f "$PLIST.orig"
    echo "    restored Info.plist from Info.plist.orig"
else
    echo "    no Info.plist.orig found, nothing to restore"
fi

echo "==> Removing ZombieBuddy.jar from the game"
if [ -f "$ZB_JAR" ]; then
    rm -f "$ZB_JAR"
    echo "    removed $ZB_JAR"
else
    echo "    not present"
fi

echo "==> Removing the MooGL libraries"
for lib in libmoogl.dylib libglfw.dylib; do
    if [ -f "$MOOGL_PREFIX/$lib" ]; then
        rm -f "$MOOGL_PREFIX/$lib"
        echo "    removed $MOOGL_PREFIX/$lib"
    fi
done
if [ -d "$MOOGL_PREFIX" ]; then
    if rmdir "$MOOGL_PREFIX" 2>/dev/null; then
        echo "    removed empty directory $MOOGL_PREFIX"
    else
        echo "    $MOOGL_PREFIX is not empty and was left in place"
    fi
fi

echo "==> Done"
echo "MooGL's shader cache in ~/Library/Caches/MooGL was not removed."
