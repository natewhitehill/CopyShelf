#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="${1:-$TMPDIR/CopyShelfChecks}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
xcrun xcodebuild -project CopyShelf.xcodeproj -scheme CopyShelf -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath "$out" -quiet PRODUCT_BUNDLE_IDENTIFIER=com.natewhitehill.CopyShelf.QA PRODUCT_NAME=CopyShelfQA SWIFT_ACTIVE_COMPILATION_CONDITIONS=QA build
app="$out/Build/Products/Debug/CopyShelfQA.app"
"$app/Contents/MacOS/CopyShelfQA" --run-checks "${2:-}"
