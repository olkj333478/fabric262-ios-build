#!/bin/bash
# Cross-compile the Zero VM only. The rest of the iOS class library comes from Amethyst.
set -eo pipefail
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
command -v gmake || brew install make
command -v autoconf || brew install autoconf
test -f "$(brew --prefix fontconfig)/include/fontconfig/fontconfig.h"
export PATH="$(brew --prefix make)/libexec/gnubin:$PATH"
curl -fsSL --retry 3 https://github.com/openjdk-mobile/ios-tools/releases/download/libffi-build/libffi-ios.zip -o ffi.zip
echo '4f39fd1d53fbd69d1bdbd915413077d130daa3f6792d1b3a03a690a9cbd4dea3  ffi.zip' | shasum -a 256 -c -
unzip -q ffi.zip -d ffi
test -f ffi/libffi.a
export BUILD_IOS=1 TARGET_JDK=aarch64 TARGET_VERSION=25 JVM_VARIANTS=zero
cd port
chmod +x ios-arm64-clang ios-arm64-clang++ macos-host-cc
. ./setdevkitpath.sh
ln -sfn "$themacsysroot/System/Library/Frameworks/IOKit.framework/Headers" "$ANDROID_INCLUDE/IOKit"
ln -sfn "$themacsysroot/System/Library/Frameworks/CoreAudio.framework/Headers" "$ANDROID_INCLUDE/CoreAudio"
export BUILD_SYSROOT_CFLAGS="-isysroot $themacsysroot"
cd ../jdk
# Use only the iOS toolchain and header fixes. No executable mapping or signal patches.
git apply --include='make/autoconf/*' --include='src/hotspot/os/bsd/memMapPrinter_macosx.cpp' \
  ../port/patches/jre_25/ios/1_jdk25u_ios.diff
python3 ../zero.py
flags="-arch arm64 -DHEADLESS=1 -I$ANDROID_INCLUDE -Wno-implicit-function-declaration"
bash configure --openjdk-target=aarch64-apple-ios --with-conf-name=ios-zero \
  --with-boot-jdk="$JAVA_HOME" --with-sysroot="$thesysroot" --with-toolchain-type=clang \
  --with-extra-cflags="$flags" --with-extra-cxxflags="$flags" --with-extra-ldflags="-arch arm64" \
  --with-cups-include="$themacsysroot/usr/include" --with-fontconfig-include="$(brew --prefix fontconfig)/include" \
  --with-freetype=bundled --enable-headless-only --disable-warnings-as-errors \
  --with-native-debug-symbols=none --with-jvm-variants=zero --with-jvm-features=-dtrace \
  --with-libffi-include="$PWD/../ffi/include/ffi" --with-libffi-lib="$PWD/../ffi"
echo "::notice::Compiling HotSpot Zero"
make CONF=ios-zero JOBS="$(sysctl -n hw.ncpu)" hotspot
mkdir -p ../vm
cp build/ios-zero/jdk/lib/zero/libjvm.dylib ../vm/
cd ../vm
lipo libjvm.dylib -verify_arch arm64
xcrun vtool -show-build libjvm.dylib | grep -E 'platform +IOS$'
otool -L libjvm.dylib
nm -gU libjvm.dylib > symbols.txt
grep ' _JNI_CreateJavaVM$' symbols.txt
LC_ALL=C grep -aq 'Zero VM' libjvm.dylib
nm -u libjvm.dylib > imports.txt
if grep -E 'pthread_jit|JIT26|DeviceHasTXM' imports.txt; then exit 1; fi
