# MooGLLoader

Tiny ZombieBuddy preload jar for the MooGL workshop item. On macOS arm64 only,
`com.fulcrologic.moogl.PreMain.premain` sets `org.lwjgl.opengl.libname` and
`org.lwjgl.glfw.libname` to `<mod>/libs/libmoogl.dylib` and `<mod>/libs/libglfw.dylib`
(the jar is served from `<mod>/42/media/java/MooGLLoader.jar`). Values the user already
set are kept. It prints one `[MooGLLoader]` line. No dependencies beyond the JDK.

## Dylib hash check

ZombieBuddy approves and signs only the jar, not the dylibs next to it. So the build
embeds the expected SHA-256 of `libmoogl.dylib` and `libglfw.dylib` in the jar as the
resource `moogl-hashes.properties`, and `premain` hashes both files before setting
anything. If a dylib is missing, differs from the embedded hash, or the jar has no hash
for it, it prints one `[MooGLLoader]` line to stderr and sets no property. Because the
jar is signed, the signature covers the hashes and so, indirectly, the libraries.

The Gradle build requires both hashes and fails without them:

    ./gradlew build -Pmoogl.libmoogl.sha256=<64 hex> -Pmoogl.libglfw.sha256=<64 hex>

`workshop/make-workshop-item.sh` computes them from the freshly built dylibs and passes
them, so the jar and the dylibs always match.

mod.info needs `javaJarFile=media/java/MooGLLoader.jar`, `javaPkgName=com.fulcrologic.moogl`
and `javaPreload=true`. The jar manifest carries `ZB-Preload: true`.

## Signing

ZombieBuddy only preloads signed jars. The zb-gradle-plugin signs the jar with the
publisher's key from `~/.gradle/gradle.properties` and writes `MooGLLoader.jar.zbs`.
