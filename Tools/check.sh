#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
build="${1:-$TMPDIR/CopyShelfCoreChecks}"
mkdir -p "$build"
build="$(cd "$build" && pwd)"
xcrun swiftc -module-cache-path "$build/ModuleCache" Source/Library.swift Source/Sync.swift Tests/CoreChecks.swift -o "$build/checks"
"$build/checks" "$build"
