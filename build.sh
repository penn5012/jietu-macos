#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-$PWD/build/Grab.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
build_dir="$(mktemp -d)"
trap 'rm -rf "$build_dir"' EXIT
swiftc -module-cache-path "${JIETU_MODULE_CACHE:-$build_dir/modules}" -O -target arm64-apple-macosx14.0 main.swift SelfTest.swift -o "$build_dir/arm64"
swiftc -module-cache-path "${JIETU_MODULE_CACHE:-$build_dir/modules}" -O -target x86_64-apple-macosx14.0 main.swift SelfTest.swift -o "$build_dir/x86_64"
swift -module-cache-path "${JIETU_MODULE_CACHE:-$build_dir/modules}" DrawIcon.swift "$app/Contents/Resources/AppIcon.icns"
lipo -create "$build_dir/arm64" "$build_dir/x86_64" -output "$app/Contents/MacOS/Grab"
codesign --force --sign - "$app"
