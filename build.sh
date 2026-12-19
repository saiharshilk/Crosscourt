#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="../Crosscourt.app"
mkdir -p "$app/Contents/"{Resources,MacOS}
cp -R Assets/. "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
swiftc "${1:--O}" -swift-version 5 *.swift -o "$app/Contents/MacOS/Crosscourt"
codesign --force --sign - "$app"
