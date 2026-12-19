#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
out="${1:-$(mktemp -d "$TMPDIR/CopyShelfInstall.XXXXXXXX")}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
image="$out/Install CopyShelf.dmg"
[ ! -e "$image" ] || { echo "Choose a new output directory."; exit 1; }
xcrun xcodebuild -project CopyShelf.xcodeproj -scheme CopyShelf -configuration Release \
   -destination 'generic/platform=macOS' -derivedDataPath "$out/universal" -quiet \
   'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
app="$out/universal/Build/Products/Release/CopyShelf.app"
codesign --verify --strict --all-architectures "$app"
stage="$(mktemp -d "$out/install.XXXXXXXX")"
bundle="$stage/Install CopyShelf.app"
mkdir -p "$bundle/Contents"/{MacOS,Helpers,Resources}
ditto "$app" "$bundle/Contents/Helpers/CopyShelf.app"
cp AppIcon.icns "$bundle/Contents/Resources/"
plist="$bundle/Contents/Info.plist"
cp "$app/Contents/Info.plist" "$plist"
plutil -replace CFBundleName -string "Install CopyShelf" "$plist"
plutil -replace CFBundleDisplayName -string "Install CopyShelf" "$plist"
plutil -replace CFBundleExecutable -string "CopyShelfInstaller" "$plist"
plutil -replace CFBundleIdentifier -string "com.natewhitehill.CopyShelf.Installer" "$plist"
plutil -remove LSUIElement "$plist"
for arch in arm64 x86_64; do
    xcrun swiftc -parse-as-library -O -module-cache-path "$out/SwiftCache" -target "${arch}-apple-macosx26.0" Tools/Installer.swift -o "$out/setup-$arch"
done
xcrun lipo -create "$out/setup-arm64" "$out/setup-x86_64" -output "$bundle/Contents/MacOS/CopyShelfInstaller"
codesign --sign - --options runtime --timestamp=none "$bundle"
codesign --verify --strict --deep --all-architectures "$bundle"
xcrun swiftc -parse-as-library -D INSTALL_CHECKS -module-cache-path "$out/SwiftCache" Tools/Installer.swift Tests/InstallerChecks.swift -o "$out/installer-checks"
"$out/installer-checks" "$bundle/Contents/Helpers/CopyShelf.app"
hdiutil create -quiet -volname 'CopyShelf' -format UDZO -fs HFS+ -srcfolder "$stage" "$image"
hdiutil verify -quiet "$image"
echo "$image"
