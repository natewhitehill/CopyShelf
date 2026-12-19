#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
out="${1:-$(mktemp -d "$TMPDIR/CopyShelfPublic.XXXXXXXX")}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
image="$out/CopyShelf.dmg"
[ ! -e "$image" ] || { echo "Choose a new output directory." >&2; exit 1; }

# Package a fresh build. Never copy an installed app, preferences or sync files.
build="$(mktemp -d "$out/build.XXXXXXXX")"
Tools/build.sh "$build"
stage="$(mktemp -d "$out/volume.XXXXXXXX")"
chmod 755 "$stage"
ditto --noextattr --norsrc --noacl "$build/Build/Products/Release/CopyShelf.app" "$stage/CopyShelf.app"
codesign --verify --strict --all-architectures "$stage/CopyShelf.app"
if LC_ALL=C grep -aEq '/(Users|var/folders)/' "$stage/CopyShelf.app/Contents/MacOS/CopyShelf"; then
    echo "The release executable contains local build paths." >&2
    exit 1
fi
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname CopyShelf -format UDZO -fs HFS+ -srcfolder "$stage" "$image"
hdiutil verify -quiet "$image"
echo "$image"
(cd "$out" && shasum -a 256 CopyShelf.dmg)
