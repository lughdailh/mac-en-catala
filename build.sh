#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/Mac en català.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/{perapp_ca.py,apps-en-catala.sh,AppIcon.icns,LICENSE,UPSTREAM.txt} "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
xcrun swiftc -O -target arm64-apple-macos15.1 -o "$app/Contents/MacOS/MacEnCatala" Sources/MacEnCatala.swift
codesign --force --sign - "$app"
codesign --verify --strict "$app"
