#!/bin/bash
# Build the native Apple silicon app under a private target directory.
set -euo pipefail
cd "$(dirname "$0")"
test "$(uname -s)" = Darwin && test "$(uname -m)" = arm64 || { echo 'Use an Apple silicon Mac.' >&2; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR="$PWD/target"
# Keep local paths out of panic messages and dependency source locations.
export CARGO_ENCODED_RUSTFLAGS="--remap-path-prefix=$HOME=/builder"$'\x1f'"--remap-path-prefix=$PWD=/src/cove"$'\x1f'"--remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo"
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
test "$(awk -F'"' '/^version *=/ {print $2; exit}' Cargo.toml)" = "$version"
cargo test --locked --release
cargo build --locked --release
app="$CARGO_TARGET_DIR/Cove 2.0 Preview.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$CARGO_TARGET_DIR/release/cove" "$app/Contents/MacOS/CovePreview"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/Cove.icns "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --entitlements Resources/Cove.entitlements "$app"
codesign --verify --strict --deep "$app"
lipo -verify_arch arm64 "$app/Contents/MacOS/CovePreview"
printf 'Built %s\n' "$app"
