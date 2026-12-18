#!/bin/bash
# Called in the pinned Amethyst checkout using Temurin 8 (javah).
set -euo pipefail
tmp="$RUNNER_TEMP/ios-bindings"
mkdir -p "$tmp" Natives/resources/Licenses
fw="$PWD/Natives/resources/Frameworks"
licenses="$PWD/Natives/resources/Licenses"
fetch() { curl --fail --silent --show-error --location --retry 3 --max-time 120 "$1" -o "$2"; }

# Match the embedded 3.3.3 core. Amethyst merges JavaApp/libs/lwjgl/*.jar into lwjgl.jar.
url=https://repo.maven.apache.org/maven2/org/lwjgl/lwjgl-spvc/3.3.3/lwjgl-spvc-3.3.3.jar
fetch "$url" "$tmp/spvc.jar"
fetch "$url.sha1" "$tmp/spvc.sha1"
echo "$(awk '{print $1;exit}' "$tmp/spvc.sha1")  $tmp/spvc.jar" | shasum -c -
cp "$tmp/spvc.jar" JavaApp/libs/lwjgl/lwjgl-spvc.jar
fetch https://raw.githubusercontent.com/LWJGL/lwjgl3/f0ec1437a6149dae00eaa27c47268e5e4efb129f/LICENSE.md "$licenses/LWJGL.md"
# Check every symbol eagerly bound by Spvc.Functions, including spvc_get_version.
spvc=Natives/external/MobileGlues/src/main/cpp/libraries/ios/libspirv-cross-c-shared.0.dylib
nm -arch arm64 -gU "$spvc" > "$tmp/spvc.exports"
"$JAVA_HOME/bin/javap" -classpath "$tmp/spvc.jar" -c -p 'org.lwjgl.util.spvc.Spvc$Functions' > "$tmp/spvc.code"
python3 - "$tmp" <<'PY'
import pathlib, re, sys
d = pathlib.Path(sys.argv[1])
required = set(re.findall(r'// String (spvc_\w+)', (d/'spvc.code').read_text()))
exports = set(re.findall(r'\b_(spvc_\w+)', (d/'spvc.exports').read_text()))
assert 'spvc_get_version' in required and len(required) > 100, len(required)
assert not required - exports, sorted(required - exports)
print('PASS: all', len(required), 'SPVC symbols exported by iOS arm64')
PY

# Build the native counterpart of Minecraft 26.2's JNA 5.17.0, using the same
# static iOS libffi archive as Zero. No macOS JNA native is copied to the app.
cd "$tmp"
jna=https://raw.githubusercontent.com/java-native-access/jna/695ae749e7bfd92f88324147c5d96b7129efec3e
for f in dispatch.c dispatch.h callback.c protect.h; do fetch "$jna/native/$f" "$f"; done
fetch "$jna/AL2.0" "$licenses/JNA-Apache-2.0.txt"
fetch "$jna/dist/jna.jar" jna.jar
test "$(git hash-object jna.jar)" = 7b920a8beb23b578f0b9f4ff9a8bb517602cd9b9
"$JAVA_HOME/bin/javah" -classpath jna.jar com.sun.jna.Native com.sun.jna.Function
fetch https://github.com/openjdk-mobile/ios-tools/releases/download/libffi-build/libffi-ios.zip ffi.zip
echo '4f39fd1d53fbd69d1bdbd915413077d130daa3f6792d1b3a03a690a9cbd4dea3  ffi.zip' | shasum -a 256 -c -
unzip -qo ffi.zip -d ffi
out="$fw/libjnidispatch.dylib"
# ABI version and header checksum from the release's common.xml.
xcrun --sdk iphoneos clang -target arm64-apple-ios14.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
  -dynamiclib -O2 -DNO_JAWT -D_REENTRANT -DTARGET_RT_MAC_CFM=0 \
  -DJNA_JNI_VERSION='"7.0.4"' -DCHECKSUM='"5fb98531302accd485c534c452dd952a"' \
  -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" -Iffi/include/ffi -Iffi/include \
  dispatch.c callback.c ffi/libffi.a -install_name @rpath/libjnidispatch.dylib -o "$out"
xcrun vtool -show-build "$out" | grep -E 'platform +IOS$'
nm -arch arm64 -gU "$out" > jna.exports
grep ' _Java_com_sun_jna_Native_getNativeVersion$' jna.exports

stb=https://raw.githubusercontent.com/nothings/stb/904aa67e1e2d1dec92959df63e700b166d5c1022
fetch "$stb/stb_image_resize2.h" stb_image_resize2.h
test "$(git hash-object stb_image_resize2.h)" = 079897658d44f9b50820a4879941ac5e6cc638c2
fetch "$stb/LICENSE" "$licenses/stb.txt"
xcrun --sdk iphoneos clang -target arm64-apple-ios14.0 -isysroot "$(xcrun --sdk iphoneos --show-sdk-path)" \
  -dynamiclib -O2 -I. -I"$JAVA_HOME/include" -I"$JAVA_HOME/include/darwin" \
  "$GITHUB_WORKSPACE/ame26.c" -install_name @rpath/libame26.dylib -o "$fw/libame26.dylib"
xcrun vtool -show-build "$fw/libame26.dylib" | grep -E 'platform +IOS$'
