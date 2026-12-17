#!/bin/bash
set -euo pipefail
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 brew install ldid
tar xf launcher.tar
app=Payload/AngelAuraAmethyst.app
vm="$app/java_runtimes/java-25-openjdk/lib/server/libjvm.dylib"
install -m 755 libjvm.dylib "$vm"
ldid -S "$app"
ldid -Sentitlements.sideload.xml "$app/AngelAuraAmethyst"
zip -qy -r Fabric262-Zero.ipa Payload
python3 verify.py Fabric262-Zero.ipa
