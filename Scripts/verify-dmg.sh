#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw -o - Sources/Info.plist)
name="EtherLink-$version-macOS-universal.dmg"
(cd out && shasum -a 256 -c "$name.sha256")
hdiutil verify -quiet "out/$name"
mount=$(mktemp -d "$PWD/out/mount.XXXXXX")
trap 'hdiutil detach "$mount" -quiet && rmdir "$mount"' EXIT
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mount" "out/$name"
[[ $(readlink "$mount/Applications") == /Applications && -s "$mount/Install.txt" ]]
app="$mount/EtherLink.app"
payload="$app/Contents/Resources/Driver"
[[ $(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist") == "$version" ]]
codesign --verify --deep --strict --all-architectures "$app"
for exe in "$app/Contents/MacOS/EtherLink" "$payload/edimax_driver" "$payload/remove-service"; do
    echo "$(basename "$exe") $(lipo -archs "$exe")"
    lipo "$exe" -verify_arch arm64
    lipo "$exe" -verify_arch x86_64
    codesign --verify --strict --all-architectures "$exe"
    for cpu in arm64 x86_64; do
        xcrun vtool -arch "$cpu" -show-build "$exe" | grep -E 'minos 14\.0(\.0)?$'
    done
done
echo "Native execution on $(uname -m)"
"$app/Contents/MacOS/EtherLink" --verify-bundle
"$payload/edimax_driver" --version
bash -n "$payload/service.sh"
plutil -lint "$payload/com.edimax.ax88179.driver.plist"
