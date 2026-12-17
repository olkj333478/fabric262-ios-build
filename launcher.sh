#!/bin/bash
set -euo pipefail
cd app
git apply --check ../launcher.patch
git apply ../launcher.patch
rm Natives/resources/UniversalJIT26{,Extension}.js
rm -r Natives/resources/Frameworks/{AltKit,CAltKit}.framework
python3 ../profile.py
test "$(xcrun --sdk iphoneos --show-sdk-version | cut -d. -f1)" -ge 26
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 brew install ldid
export CMAKE_POLICY_VERSION_MINIMUM=3.5
mkdir -p depends
curl -fsSL --retry 3 "https://assets.angelauramc.dev/openjdk/ios-arm64/jre25-ios-aarch64.zip" -o "$RUNNER_TEMP/jre25.zip"
unzip -jo "$RUNNER_TEMP/jre25.zip" "jre25-*.tar.xz" -d depends
make payload RUNNER=1 RELEASE=1 PLATFORM=2 BOOTJDK="$JAVA_HOME/bin"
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
