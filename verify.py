"""Reject an incomplete payload, an unexpected JVM or remaining JIT activation code."""
from pathlib import Path
import io
import json
import sys
import zipfile

def verify(path):
    with zipfile.ZipFile(path) as ipa:
        assert ipa.testzip() is None
        app = "Payload/AngelAuraAmethyst.app/"
        home = app + "java_runtimes/java-25-openjdk/lib/"
        files = ipa.namelist()
        assert [f for f in files if f.endswith("/libjvm.dylib")] == [home + "server/libjvm.dylib"]
        assert not any("UniversalJIT" in f or "AltKit.framework/" in f for f in files)
        assert ipa.read(home + "jvm.cfg").strip() == b"-server KNOWN"
        assert all(ipa.getinfo(home + f).file_size for f in ["libjli.dylib", "modules"])
        vm = ipa.read(home + "server/libjvm.dylib")
        assert b"Zero VM" in vm and b"64-Bit Server VM" not in vm
        assert b"pthread_jit_write_protect_np" not in vm
        assert json.loads(ipa.read(app + "fabric262.json"))["id"] == "fabric-loader-0.19.3-26.2"
        profile = json.loads(ipa.read(app + "fabric12111.json"))
        assert profile["id"] == "fabric-loader-0.19.3-1.21.11" and profile["inheritsFrom"] == "1.21.11"
        print("PASS: Fabric 1.21.11 and 26.2 packaged")
        launcher = ipa.read(app + "AngelAuraAmethyst")
        assert b"-Xint" in launcher and b"-XX:-UseCompiler" in launcher
        assert b"-Dorg.lwjgl.spvc.libname=%@/Frameworks/libspirv-cross-c-shared.0.dylib" in launcher
        assert b"-Djna.boot.library.path=%@/Frameworks" in launcher and b"-Djna.nounpack=true" in launcher
        assert b"Preselected OpenGL renderer" in launcher and b"libmobileglues.dylib" in launcher
        renderer = ipa.read(app + "Frameworks/libmobileglues.dylib")
        for marker in (b"_glShaderSource", b"_glGetShaderiv", b"_glGetString", b"|ios-es3-v2|"):
            assert marker in renderer, marker
        for backend in ("libGLESv2", "libEGL"):
            rel = f"Frameworks/{backend}.framework/{backend}"
            assert ipa.getinfo(app + rel).file_size > 0
            assert ("@executable_path/" + rel).encode() in renderer
        print("PASS: early renderer selection, patched MobileGlues converter and ANGLE backends")
        with zipfile.ZipFile(io.BytesIO(ipa.read(app + "libs/lwjgl.jar"))) as lwjgl:
            for name in ("Spvc", "Spvc$Functions"):
                cls = lwjgl.read("org/lwjgl/util/spvc/" + name + ".class")
                assert cls.startswith(bytes.fromhex("cafebabe"))
            assert b"org.lwjgl.spvc.libname" in lwjgl.read("org/lwjgl/system/Configuration.class")
            glfw = lwjgl.read("org/lwjgl/glfw/GLFW.class")
            for method in (b"glfwPlatformSupported", b"glfwGetMonitorName", b"glfwSetPreeditCursorRectangle",
                           b"glfwSetIMEStatusCallback", b"glfwSetPreeditCallback"):
                assert method in glfw, method
            for name in ("glfw/GLFWIMEStatusCallback", "glfw/GLFWPreeditCallback", "openal/SOFTSystemEventProc"):
                for suffix in ("", "I", "$Container"):
                    assert lwjgl.getinfo("org/lwjgl/" + name + suffix + ".class").file_size > 0
            assert b"nstbir_resize_uint8_linear" in lwjgl.read("org/lwjgl/stb/STBImageResize.class")
            assert b"alcEventControlSOFT" in lwjgl.read("org/lwjgl/openal/SOFTSystemEvents.class")
            assert b"(Ljava/lang/CharSequence;Ljava/lang/CharSequence;Ljava/lang/CharSequence;Ljava/lang/CharSequence;I)I" in lwjgl.read("org/lwjgl/util/tinyfd/TinyFileDialogs.class")
        bridge = ipa.read(app + "Frameworks/libame26.dylib")
        assert b"_Java_org_lwjgl_stb_STBImageResize_nstbir_1resize_1uint8_1linear" in bridge
        assert b"_Java_org_lwjgl_openal_SOFTSystemEvents_setEvents" in bridge
        print("PASS: packaged GLFW, OpenAL, image resize and dialog bindings")
        for lib, symbol in [("libspirv-cross-c-shared.0.dylib", b"_spvc_get_version"),
                            ("libjnidispatch.dylib", b"_Java_com_sun_jna_Native_getNativeVersion")]:
            assert symbol in ipa.read(app + "Frameworks/" + lib)
        print("PASS: packaged LWJGL SPVC, SPIRV-Cross, JNA and launch options")
        assert b"canDownloadResources" in launcher
        assert b"finishVersionInstallation:" in launcher
        assert b"downloadVersion:completion:" in launcher
        assert b"checkAccessWithDialog:" not in launcher
        assert b"Minecraft can't be legally installed" not in launcher
        for symbol in (b"JIT26", b"MirrorMappedCodeCache", b"enableJITWithAltKit", b"stikjit:",
                       b"sidejit-enable", b"invokeAfterJITEnabled", b"_ptrace", b"AltKit.framework"):
            assert symbol not in launcher, symbol

if __name__ == "__main__":
    verify(Path(sys.argv[1]))
