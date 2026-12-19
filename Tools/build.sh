#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="${1:-$TMPDIR/CopyShelfRelease}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
xcrun xcodebuild -project CopyShelf.xcodeproj -scheme CopyShelf -configuration Release \
   -destination 'generic/platform=macOS' -derivedDataPath "$out" -quiet \
   'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
   DEPLOYMENT_LOCATION=NO DEPLOYMENT_POSTPROCESSING=YES \
   STRIP_INSTALLED_PRODUCT=YES STRIP_STYLE=all build
app="$out/Build/Products/Release/CopyShelf.app"
for arch in arm64 x86_64; do
    xcrun lipo "$app/Contents/MacOS/CopyShelf" -verify_arch "$arch"
done
codesign --verify --strict --all-architectures --verbose=2 "$app"
echo "$app"
