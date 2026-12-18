"""Prepare the same Java bindings for the compatibility test and the iOS build."""
import hashlib
import io
from pathlib import Path
import subprocess
import zipfile

src = Path("JavaApp/src/lwjgl/org/lwjgl")
libs = Path("JavaApp/libs/lwjgl")
maven = "https://repo.maven.apache.org/maven2/org/lwjgl"

def fetch(url):
    return subprocess.check_output(["curl", "-fsSL", "--proto", "=https", "--retry", "3",
                                    "--max-time", "120", url])

def jar(module, version, suffix=""):
    url = f"{maven}/lwjgl-{module}/{version}/lwjgl-{module}-{version}{suffix}.jar"
    data = fetch(url)
    assert hashlib.sha1(data).hexdigest() == fetch(url + ".sha1").decode().split()[0]
    return data

# Use 3.3.x's FFICIF callback ABI. Loading desktop GLFW would replace the iOS
# window and input bridge, so include only the generated callback types.
with zipfile.ZipFile(libs / "lwjgl-compat.jar", "w", zipfile.ZIP_DEFLATED) as out:
    for module, types in [("glfw", ["GLFWPreeditCallback", "GLFWIMEStatusCallback"]),
                          ("openal", ["SOFTSystemEventProc"])]:
        with zipfile.ZipFile(io.BytesIO(jar(module, "3.3.6"))) as archive:
            for name in types:
                for suffix in ("", "I", "$Container"):
                    file = f"org/lwjgl/{module}/{name}{suffix}.class"
                    out.writestr(file, archive.read(file))

def extend(module, name, extra):
    # Preserve the old entry points used by mods and add 26.2 overloads.
    with zipfile.ZipFile(io.BytesIO(jar(module, "3.3.3", "-sources"))) as archive:
        source = archive.read(f"org/lwjgl/{name}.java").decode().rstrip()
    assert source.endswith("}")
    target = src / (name + ".java")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(source[:-1] + "\n    // iOS compatibility additions\n" + extra + "\n}\n")

extend("tinyfd", "util/tinyfd/TinyFileDialogs", """
    public static int tinyfd_messageBox(CharSequence title, CharSequence message,
                                        CharSequence dialog, CharSequence icon, int defaultButton) {
        try (MemoryStack stack = MemoryStack.stackPush()) {
            return ntinyfd_messageBox(memAddressSafe(stack.UTF8Safe(title)), memAddressSafe(stack.UTF8Safe(message)),
                memAddress(stack.ASCII(dialog)), memAddress(stack.ASCII(icon)), defaultButton);
        }
    }
""")
extend("stb", "stb/STBImageResize", """
    static { System.loadLibrary("ame26"); }
    public static native long nstbir_resize_uint8_linear(long in, int w, int h, int stride,
        long out, int outW, int outH, int outStride, int layout);
""")
