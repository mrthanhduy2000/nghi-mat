#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d "$PWD/.build.XXXXXX")
trap 'rm -rf "$stage"' EXIT
bundle="$stage/NghiMat.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
cp Resources/* ../Shared/rhythms.json ../Shared/history-v1.json "$bundle/Resources/"
cat >"$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>vn.cagao.nghimat</string>
<key>CFBundleExecutable</key><string>NghiMat</string>
<key>CFBundleName</key><string>Nghỉ Mắt</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>6.2.0</string>
<key>CFBundleVersion</key><string>620</string>
<key>NghiMatRelease</key><string>1.2</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macos13.0" *.swift -o "$bundle/MacOS/NghiMat"
codesign --force --sign - "$stage/NghiMat.app"
codesign --verify --strict "$stage/NghiMat.app"
"$bundle/MacOS/NghiMat" --check
if [[ -d NghiMat.app ]]; then mv NghiMat.app "$stage/old.app"; fi
if ! mv "$stage/NghiMat.app" NghiMat.app; then
  if [[ -d "$stage/old.app" ]]; then mv "$stage/old.app" NghiMat.app; fi
  exit 1
fi
