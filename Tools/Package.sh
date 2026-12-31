#!/bin/bash
# Build and inspect a read-only, drag-to-Applications disk image.
set -euo pipefail
app=$1
image=$2
arch=$3
work=$(mktemp -d "$PWD/.build/cove-package.XXXXXXXX")
bundle="Cove 2.0 Preview.app"
stage="$work/stage"
mount="$work/check"
attached=false
cleanup() {
    if $attached; then
        hdiutil detach "$mount" -quiet || return
    fi
    # Only our private packaging workspace, with the volume unmounted.
    if [[ "$work" == "$PWD"/.build/cove-package.* ]]; then
        rm -rf -- "$work"
    fi
}
trap cleanup EXIT
mkdir "$stage" "$mount"
ditto --noextattr "$app" "$stage/$bundle"
ln -s /Applications "$stage/Applications"
cp -X "Resources/Install Cove.txt" "$stage/"
cp -X LICENSE "$stage/LICENSE.txt"
cp -X Resources/Cove.icns "$stage/.VolumeIcon.icns"
SetFile -a C "$stage"

hdiutil create -quiet -fs HFS+ -format UDZO -volname "Cove" -srcfolder "$stage" "$work/Cove.dmg"
hdiutil verify -quiet "$work/Cove.dmg"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$mount" "$work/Cove.dmg"
attached=true
copy="$mount/$bundle"
codesign --verify --deep --strict --verbose=2 "$copy"
plutil -lint "$copy/Contents/Info.plist"
lipo -verify_arch "$arch" "$copy/Contents/MacOS/CovePreview"
test -x "$copy/Contents/MacOS/CovePreview"
test "$(plutil -extract CFBundleIdentifier raw "$copy/Contents/Info.plist")" = local.cove.preview2
test "$(plutil -extract CFBundleExecutable raw "$copy/Contents/Info.plist")" = CovePreview
for field in CFBundleDisplayName CFBundleName; do
    test "$(plutil -extract "$field" raw "$copy/Contents/Info.plist")" = Cove
done
cmp "Resources/Install Cove.txt" "$mount/Install Cove.txt"
cmp LICENSE "$mount/LICENSE.txt"
test "$(readlink "$mount/Applications")" = /Applications
cmp "$app/Contents/MacOS/CovePreview" "$copy/Contents/MacOS/CovePreview"
cmp Resources/Cove.icns "$copy/Contents/Resources/Cove.icns"
cmp Resources/Info.plist "$copy/Contents/Info.plist"
hdiutil detach -quiet "$mount"
attached=false
mv "$work/Cove.dmg" "$image"
name=$(basename "$image")
(
    cd "$(dirname "$image")"
    shasum -a 256 "$name" > "$name.sha256"
    shasum -a 256 -c "$name.sha256"
)
du -h "$image"
