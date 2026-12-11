#!/bin/bash
# Builds the complete Steam Workshop item for MooGL under workshop/build/Workshop/MooGL/:
#   workshop.txt, preview.png (256x256, from item/logo.png)
#   Contents/mods/MooGL/42/{mod.info,poster.png (512x512, from item/logo.png)}
#   Contents/mods/MooGL/42/media/java/MooGLLoader.jar and .jar.zbs (signed with your ZB key)
#   Contents/mods/MooGL/common/poster.png (keeps common/ from being empty)
#   Contents/mods/MooGL/libs/{libmoogl,libglfw}.dylib
#   Contents/mods/MooGL/{LICENSES/,VERSION}
# and workshop/build/upload.vdf for steamcmd +workshop_build_item, and the GitHub release
# assets in workshop/build/release/ (both dylibs, MooGL-mod.zip, SHA256SUMS.txt).
# The dylibs are built for macOS $MACOSX_DEPLOYMENT_TARGET (default 13.0) and verified with
# otool; their SHA-256s are built into the loader jar, which the script then builds and signs.
# Usage: workshop/make-workshop-item.sh [--no-build]
#   --no-build  reuse MooGL/build dylibs (still verified), still rebuild and sign the jar
# Does not touch ~/.local/lib, ~/Zomboid, the game install, or Info.plist.
set -euo pipefail

# A CDPATH in the environment makes `cd` print paths and breaks build_deps.sh
unset CDPATH

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MOOGL_DIR="$REPO_ROOT/MooGL"
ITEM_SRC="$SCRIPT_DIR/item"
LOADER_DIR="$SCRIPT_DIR/loader"
OUT="$SCRIPT_DIR/build/Workshop/MooGL"
MOD="$OUT/Contents/mods/MooGL"

export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-13.0}"

BUILD=1
for arg in "$@"; do
    case "$arg" in
        --no-build) BUILD=0 ;;
        -h|--help) sed -n 2,13p "$0"; exit 0 ;;
        *) echo "Unknown argument: $arg" >&2; exit 2 ;;
    esac
done

if [ "$BUILD" -eq 1 ]; then
    echo "==> Fetching the MooGL source"
    (cd "$REPO_ROOT" && git submodule update --init MooGL)
    echo "==> Building MooGL dependencies (macOS $MACOSX_DEPLOYMENT_TARGET)"
    (cd "$MOOGL_DIR" && tools/build_deps.sh)
    echo "==> Building libmoogl.dylib and libglfw.dylib (macOS $MACOSX_DEPLOYMENT_TARGET)"
    # An environment change does not invalidate objects, so drop the library objects and the two
    # dylibs (the dependency builds under submodules/ are kept) and let make rebuild exactly those.
    (cd "$MOOGL_DIR" && find build/core -type f \( -name '*.o' -o -name '*.d' \) -delete \
        && rm -f build/libmoogl.dylib build/libglfw.dylib build/src/mgl_toolchain.o \
        && make -j"$(sysctl -n hw.ncpu)" build/libmoogl.dylib build/libglfw.dylib)
else
    echo "==> Skipping the build (--no-build)"
fi

for lib in libmoogl.dylib libglfw.dylib; do
    if [ ! -f "$MOOGL_DIR/build/$lib" ]; then
        echo "Missing $MOOGL_DIR/build/$lib; run without --no-build." >&2
        exit 1
    fi
    minos="$(otool -l "$MOOGL_DIR/build/$lib" | awk '/LC_BUILD_VERSION/{b=1} b&&$1=="minos"{print $2; exit}')"
    echo "    $lib minos $minos"
    if [ "$minos" != "$MACOSX_DEPLOYMENT_TARGET" ]; then
        echo "$lib has minos '$minos', not the requested $MACOSX_DEPLOYMENT_TARGET" >&2
        exit 1
    fi
done

MOOGL_SHA="$(shasum -a 256 "$MOOGL_DIR/build/libmoogl.dylib" | cut -d' ' -f1)"
GLFW_SHA="$(shasum -a 256 "$MOOGL_DIR/build/libglfw.dylib" | cut -d' ' -f1)"

echo "==> Building and signing the loader jar"
(cd "$LOADER_DIR" && ./gradlew --console=plain -q clean build \
    -Pmoogl.libmoogl.sha256="$MOOGL_SHA" -Pmoogl.libglfw.sha256="$GLFW_SHA")
JAR="$LOADER_DIR/build/libs/MooGLLoader.jar"
for f in "$JAR" "$JAR.zbs"; do
    [ -f "$f" ] || { echo "Missing $f (is the ZB signing key configured in ~/.gradle/gradle.properties?)" >&2; exit 1; }
done

echo "==> Assembling $OUT"
rm -rf "$OUT" "$SCRIPT_DIR/build/MooGL"
mkdir -p "$MOD/42/media/java" "$MOD/common" "$MOD/libs" "$MOD/LICENSES"

# Artwork from workshop/item/logo.png: a 256x256 Workshop preview (the game's uploader
# expects that size, and Steam caps previews at 1 MB) and a 512x512 mod-list poster.
sips -s format png -z 256 256 "$ITEM_SRC/logo.png" --out "$OUT/preview.png" >/dev/null
sips -s format png -z 512 512 "$ITEM_SRC/logo.png" --out "$MOD/42/poster.png" >/dev/null
cp "$MOD/42/poster.png" "$MOD/common/poster.png"   # keeps common/ from being empty

cp "$ITEM_SRC/workshop.txt" "$OUT/workshop.txt"
cp "$ITEM_SRC/42/mod.info" "$MOD/42/mod.info"
cp "$JAR" "$JAR.zbs" "$MOD/42/media/java/"
cp "$MOOGL_DIR/build/libmoogl.dylib" "$MOOGL_DIR/build/libglfw.dylib" "$MOD/libs/"
cp "$SCRIPT_DIR"/LICENSES/* "$MOD/LICENSES/"

{
    echo "MooGL commit: $(git -C "$MOOGL_DIR" rev-parse HEAD)"
    echo "deployment target: macOS $MACOSX_DEPLOYMENT_TARGET"
    echo "sha256:"
    (cd "$MOD" && shasum -a 256 libs/libmoogl.dylib libs/libglfw.dylib 42/media/java/MooGLLoader.jar)
} > "$MOD/VERSION"

# steamcmd upload description (the game's own uploader refuses .dylib files).
# publishedfileid comes from an id= line in item/workshop.txt; 0 creates a new item.
ITEM_ID="$(sed -n 's/^id=//p' "$ITEM_SRC/workshop.txt" | tr -d '[:space:]')"
case "$(sed -n 's/^visibility=//p' "$ITEM_SRC/workshop.txt" | tr -d '[:space:]')" in
    public) VIS=0 ;; friendsOnly) VIS=1 ;; unlisted) VIS=3 ;; *) VIS=2 ;;
esac
vdf_escape() { sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
TITLE="$(sed -n 's/^title=//p' "$ITEM_SRC/workshop.txt" | vdf_escape)"
DESC="$(sed -n 's/^description=//p' "$ITEM_SRC/workshop.txt" | vdf_escape)"
NOTE="$(printf '%s' "${CHANGENOTE:-MooGL $(git -C "$MOOGL_DIR" rev-parse --short HEAD), loader $(shasum -a 256 "$JAR" | cut -c1-12)}" | vdf_escape)"
VDF="$SCRIPT_DIR/build/upload.vdf"
cat > "$VDF" <<EOF
"workshopitem"
{
	"appid"		"108600"
	"publishedfileid"		"${ITEM_ID:-0}"
	"contentfolder"		"$OUT/Contents"
	"previewfile"		"$OUT/preview.png"
	"visibility"		"$VIS"
	"title"		"$TITLE"
	"description"		"$DESC"
	"changenote"		"$NOTE"
}
EOF

# GitHub release assets: the two libraries for install.sh's MOOGL_PREBUILT_DIR, the mod
# folder as a zip (for installing without the Workshop), and their checksums.
REL="$SCRIPT_DIR/build/release"
rm -rf "$REL"
mkdir -p "$REL"
cp "$MOD/libs/libmoogl.dylib" "$MOD/libs/libglfw.dylib" "$REL/"
(cd "$OUT/Contents/mods" && ditto -c -k --norsrc --noextattr --noqtn --keepParent MooGL "$REL/MooGL-mod.zip")
(cd "$REL" && shasum -a 256 libmoogl.dylib libglfw.dylib MooGL-mod.zip > SHA256SUMS.txt)

echo "==> Done: $OUT"
echo "Release assets: $REL"
cat "$MOD/VERSION"
echo "Upload with: steamcmd +login <steam user> +workshop_build_item \"$VDF\" +quit"
if [ -z "$ITEM_ID" ]; then
    echo "No id= in item/workshop.txt: this upload creates a new item. Put its id there afterwards."
fi
