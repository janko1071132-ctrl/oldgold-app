#!/bin/bash
# Builds OldGold.app for Intel Macs with macOS 11 or newer.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf OldGold.app
mkdir -p OldGold.app/Contents/MacOS OldGold.app/Contents/Frameworks
cp Info.plist OldGold.app/Contents/
cp -R Icons OldGold.app/Contents/Resources
swiftc -O -swift-version 5 -target x86_64-apple-macos11.0 -o OldGold.app/Contents/MacOS/OldGold Sources/*.swift
clang -dynamiclib -O2 -target x86_64-apple-macos11.0 -install_name @rpath/og.dylib -compatibility_version 150 -o OldGold.app/Contents/Frameworks/og.dylib Compat/og.c \
    -Wl,-reexport_framework,CoreFoundation -framework CoreText -framework CoreVideo -framework Security
codesign --force --sign - OldGold.app/Contents/Frameworks/og.dylib
codesign --force --sign - OldGold.app
