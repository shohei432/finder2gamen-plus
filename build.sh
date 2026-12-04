#!/bin/bash
# Finder2画面プラス をビルドして配布用 ZIP を作るスクリプト
# 使い方: ./build.sh   （Xcode または Command Line Tools が必要）
set -euo pipefail

cd "$(dirname "$0")"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
OUT=build
PKG="$OUT/Finder2画面プラス"
APP="$PKG/Finder2画面プラス.app"

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$arch-apple-macosx14.0" \
    Sources/FinderPair.swift -o "$OUT/FinderPair-$arch"
done
lipo -create "$OUT/FinderPair-arm64" "$OUT/FinderPair-x86_64" -output "$APP/Contents/MacOS/FinderPair"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "Resources/はじめにお読みください.txt" "$PKG/"
codesign --force --sign - "$APP"

ditto -c -k --sequesterRsrc --keepParent "$PKG" "$OUT/Finder2gamen-Plus-v$VERSION.zip"
echo "できました: $OUT/Finder2gamen-Plus-v$VERSION.zip"
