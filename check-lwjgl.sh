#!/bin/bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# The official client is only inspected in the runner temporary directory.
fetch() { curl --fail --silent --show-error --proto '=https' --retry 3 --max-time 120 "$1" -o "$2"; }
metadata() {
    local url sha
    url=$(jq -er '.url' "$1")
    sha=$(jq -er '.sha1' "$1")
    [[ "$url" == https://piston-*.mojang.com/* && "$sha" =~ ^[0-9a-f]{40}$ ]]
    fetch "$url" "$2"
    echo "$sha  $2" | sha1sum -c -
}
fetch https://piston-meta.mojang.com/mc/game/version_manifest_v2.json "$tmp/versions"
jq -e '.versions[] | select(.id == "26.2")' "$tmp/versions" > "$tmp/version-ref"
metadata "$tmp/version-ref" "$tmp/version"
jq -e '.downloads.client' "$tmp/version" > "$tmp/client-ref"
metadata "$tmp/client-ref" "$tmp/client.jar"
url=https://repo.maven.apache.org/maven2/org/lwjgl/lwjgl-spvc/3.3.3/lwjgl-spvc-3.3.3.jar
fetch "$url" "$tmp/spvc.jar"
fetch "$url.sha1" "$tmp/spvc.sha1"
echo "$(awk '{print $1;exit}' "$tmp/spvc.sha1")  $tmp/spvc.jar" | sha1sum -c -
(
  cd app
  git apply --include='JavaApp/*' ../launcher.patch
  python3 ../lwjgl.py
  cd JavaApp
  "$JAVA_HOME_8_X64/bin/javac" -XDignore.symbol.file -cp 'libs/lwjgl/*:libs/others/*' \
      -sourcepath src/lwjgl:src/launcher -d "$tmp" $(find src/lwjgl/org/lwjgl -name "*.java" ! -path "*/input/*")
)
javac -d "$tmp" LwjglCheck.java
java -cp "$tmp:$tmp/spvc.jar:app/JavaApp/libs/lwjgl/*:app/JavaApp/libs/others/*" LwjglCheck "$tmp/client.jar"

# Compile the same translator as the iOS build, substituting only the device
# settings and persistent cache. Keep all client assets in the temp directory.
source_file=src/main/cpp/gl/glsl/glsl_for_es.cpp
git -C mobileglues apply --include="$source_file" "$PWD/mobileglues.patch"
sed -n '/^const char\* atomicCounterEmulatedWatermark/,/^std::string GLSLtoGLSLES_1(/{ /^std::string GLSLtoGLSLES_1(/!p; }' \
    "mobileglues/$source_file" > "$tmp/converter.inc"
unzip -qq "$tmp/client.jar" 'assets/minecraft/shaders/*' -d "$tmp"
g++ -std=c++17 -I"$tmp" ShaderCheck.cpp -o "$tmp/shaders" \
    -Wl,--start-group -lSPIRV $(pkg-config --libs glslang SPIRV-Tools) -Wl,--end-group \
    -lspirv-cross-c-shared -lGLESv2 -lEGL
EGL_PLATFORM=surfaceless LIBGL_ALWAYS_SOFTWARE=1 MESA_GLES_VERSION_OVERRIDE=3.0 \
    "$tmp/shaders" "$tmp/assets/minecraft/shaders"
