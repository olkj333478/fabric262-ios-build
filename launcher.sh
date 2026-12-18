#!/bin/bash
set -euo pipefail
cd app
git apply --check ../launcher.patch
git apply ../launcher.patch
git -C Natives/external/MobileGlues apply "$PWD/../mobileglues.patch"
sed -n '/^#define RENDERER_NAME_MOBILEGLUES /p' Natives/utils.h > "$RUNNER_TEMP/renderer.inc"
sed -n '/^static NSString \*rendererForLaunch(/,/^}/p' Natives/JavaLauncher.m >> "$RUNNER_TEMP/renderer.inc"
# Test the production completion code with simulated transfers on the macOS host.
installer=Natives/MinecraftResourceDownloadTask.m
sed -n '/^static BOOL isTransientDownloadError(/,/^}/p; /^static void markVerifiedProgress(/,/^}/p' "$installer" > "$RUNNER_TEMP/progress.inc"
sed -n '/^- (void)downloadVersion:/,/^}/p' "$installer" > "$RUNNER_TEMP/download.inc"
xcrun --sdk macosx clang -fobjc-arc -framework Foundation -I"$RUNNER_TEMP" ../DownloadTests.m -o "$RUNNER_TEMP/download-tests"
"$RUNNER_TEMP/download-tests"
rm Natives/resources/UniversalJIT26{,Extension}.js
rm -r Natives/resources/Frameworks/{AltKit,CAltKit}.framework
python3 ../profile.py
test "$(xcrun --sdk iphoneos --show-sdk-version | cut -d. -f1)" -ge 26
python3 ../lwjgl.py
bash ../bindings.sh
export CMAKE_POLICY_VERSION_MINIMUM=3.5
mkdir -p depends
curl -fsSL --retry 3 "https://assets.angelauramc.dev/openjdk/ios-arm64/jre25-ios-aarch64.zip" -o "$RUNNER_TEMP/jre25.zip"
unzip -jo "$RUNNER_TEMP/jre25.zip" "jre25-*.tar.xz" -d depends
make payload DEFER_SIGNING=1 RUNNER=1 RELEASE=1 PLATFORM=2 BOOTJDK="$JAVA_HOME/bin"
# Retain the JLI directory layout, but never pass a server VM to the IPA job.
app=artifacts/Payload/AngelAuraAmethyst.app
runtime="$app/java_runtimes/java-25-openjdk"
find "$runtime" -name libjvm.dylib -print -delete
test -f "$runtime/lib/libjli.dylib"
test -f "$runtime/lib/modules"
mkdir -p "$runtime/lib/server"
printf '%s\n' '-server KNOWN' > "$runtime/lib/jvm.cfg"
cp entitlements.sideload.xml artifacts/
tar -cf ../launcher.tar -C artifacts Payload entitlements.sideload.xml
