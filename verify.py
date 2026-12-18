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
        launcher = ipa.read(app + "AngelAuraAmethyst")
        assert b"-Xint" in launcher and b"-XX:-UseCompiler" in launcher
        assert b"-Dorg.lwjgl.spvc.libname=%@/Frameworks/libspirv-cross-c-shared.0.dylib" in launcher
        assert b"-Djna.boot.library.path=%@/Frameworks" in launcher and b"-Djna.nounpack=true" in launcher
        with zipfile.ZipFile(io.BytesIO(ipa.read(app + "libs/lwjgl.jar"))) as lwjgl:
            for name in ("Spvc", "Spvc$Functions"):
                cls = lwjgl.read("org/lwjgl/util/spvc/" + name + ".class")
                assert cls.startswith(bytes.fromhex("cafebabe"))
            assert b"org.lwjgl.spvc.libname" in lwjgl.read("org/lwjgl/system/Configuration.class")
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
