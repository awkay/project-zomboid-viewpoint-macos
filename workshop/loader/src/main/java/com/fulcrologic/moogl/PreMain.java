package com.fulcrologic.moogl;

import java.io.IOException;
import java.io.InputStream;
import java.net.URISyntaxException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Properties;

/**
 * ZombieBuddy preload entry point. On macOS arm64 it points LWJGL at the MooGL
 * OpenGL and GLFW dylibs shipped in this mod's libs/ directory, after checking
 * their SHA-256 against the hashes built into this jar (moogl-hashes.properties).
 * Depends on nothing but the JDK.
 */
public class PreMain {
    private static final String TAG = "[MooGLLoader] ";
    static final String GL_PROP = "org.lwjgl.opengl.libname";
    static final String GLFW_PROP = "org.lwjgl.glfw.libname";

    /** Called reflectively by ZombieBuddy (static, String[] parameter). */
    public static void premain(String[] args) {
        if (!isMacArm64()) {
            return;
        }
        Path jar;
        try {
            jar = Paths.get(PreMain.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        } catch (URISyntaxException | RuntimeException e) {
            System.err.println(TAG + "cannot resolve loader jar location: " + e);
            return;
        }
        // <mod>/42/media/java/MooGLLoader.jar -> <mod>/libs
        Path mod = jar.toAbsolutePath();
        for (int i = 0; i < 4 && mod != null; i++) {
            mod = mod.getParent();
        }
        if (mod == null) {
            System.err.println(TAG + "cannot derive mod directory from " + jar);
            return;
        }
        Properties expected = new Properties();
        try (InputStream in = PreMain.class.getResourceAsStream("/moogl-hashes.properties")) {
            if (in == null) {
                System.err.println(TAG + "no expected dylib hashes in the loader jar; not setting anything");
                return;
            }
            expected.load(in);
        } catch (IOException e) {
            System.err.println(TAG + "cannot read expected dylib hashes: " + e + "; not setting anything");
            return;
        }
        String line = apply(mod.resolve("libs"), System.getProperties(), expected);
        if (line != null) {
            System.out.println(line);
        }
    }

    /** Sets the properties if libs are present; returns the log line, or null after printing an error to stderr. */
    static String apply(Path libs, Properties props, Properties expected) {
        Path gl = libs.resolve("libmoogl.dylib");
        Path glfw = libs.resolve("libglfw.dylib");
        if (!Files.isRegularFile(gl) || !Files.isRegularFile(glfw)) {
            String line = TAG + "libmoogl.dylib and/or libglfw.dylib missing in " + libs + "; not setting anything";
            System.err.println(line);
            return null;
        }
        String bad = verify(gl, expected) + verify(glfw, expected);
        if (!bad.isEmpty()) {
            System.err.println(TAG + "dylib check failed (" + bad.trim().replaceAll(";$", "") + "); not setting anything");
            return null;
        }
        String glNote = set(props, GL_PROP, gl);
        String glfwNote = set(props, GLFW_PROP, glfw);
        return TAG + "opengl=" + glNote + " glfw=" + glfwNote;
    }

    /** Returns "" if the file's SHA-256 equals the expected one, else a short reason ending in a space. */
    private static String verify(Path file, Properties expected) {
        String name = file.getFileName().toString();
        String want = expected.getProperty(name);
        if (want == null || want.trim().isEmpty()) {
            return name + ": no expected hash; ";
        }
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            try (InputStream in = Files.newInputStream(file)) {
                byte[] buf = new byte[1 << 16];
                int n;
                while ((n = in.read(buf)) > 0) {
                    md.update(buf, 0, n);
                }
            }
            StringBuilder sb = new StringBuilder();
            for (byte b : md.digest()) {
                sb.append(String.format("%02x", b));
            }
            return sb.toString().equalsIgnoreCase(want.trim()) ? "" : name + ": hash mismatch; ";
        } catch (IOException | NoSuchAlgorithmException e) {
            return name + ": cannot hash (" + e + "); ";
        }
    }

    private static String set(java.util.Properties props, String key, Path value) {
        String existing = props.getProperty(key);
        if (existing != null) {
            return existing + " (kept user value of " + key + ")";
        }
        props.setProperty(key, value.toAbsolutePath().toString());
        return value.toAbsolutePath() + " (set " + key + ")";
    }

    private static boolean isMacArm64() {
        String os = System.getProperty("os.name", "");
        String arch = System.getProperty("os.arch", "");
        return os.startsWith("Mac") && arch.equals("aarch64");
    }
}
