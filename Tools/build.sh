#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="${1:-$TMPDIR/CopyShelfRelease}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
xcrun xcodebuild -project CopyShelf.xcodeproj -scheme CopyShelf -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$out" -quiet build
app="$out/Build/Products/Release/CopyShelf.app"
codesign --verify --strict --verbose=2 "$app"
echo "$app"
