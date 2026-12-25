#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID != 0 ]] || { echo 'Build as your normal user.' >&2; exit 1; }
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p out
stage=$(mktemp -d "$PWD/out/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/EtherLink.app"
resources="$app/Contents/Resources"
payload="$resources/Driver"
mkdir -p "$app/Contents/MacOS" "$payload"
cp Sources/Info.plist "$app/Contents/"
cp docs/Driver.md "$payload/"
cp Driver/services/*.plist Driver/LICENSE "$payload/"
plutil -lint "$app/Contents/Info.plist" "$payload"/com.edimax.ax88179.driver.plist
flags=(-O2 -Wall -Wextra -Werror=unguarded-availability -mmacosx-version-min=14.0 -arch arm64 -arch x86_64)
clang "-DEDIMAX_VERSION=\"$(cat Driver/VERSION)\"" "${flags[@]}" Driver/edimax_driver.c \
    -framework IOKit -framework CoreFoundation -framework SystemConfiguration -lpthread -o "$payload/edimax_driver"
clang "${flags[@]}" Driver/remove-service.c -framework SystemConfiguration -framework CoreFoundation -o "$payload/remove-service"
for binary in "$payload/edimax_driver" "$payload/remove-service"; do
    codesign --force --sign - --timestamp=none "$binary"
    codesign --verify --strict --all-architectures "$binary"
done
digest() { shasum -a 256 "$1" | awk '{print $1}'; }
binhash=$(digest "$payload/edimax_driver")
plisthash=$(digest "$payload/com.edimax.ax88179.driver.plist")
helperhash=$(digest "$payload/remove-service")
sed -e "s/@BINARY@/$binhash/g" -e "s/@PLIST@/$plisthash/g" -e "s/@HELPER@/$helperhash/g" \
    Scripts/service.sh > "$payload/service.sh"
bash -n "$payload/service.sh"
cat > "$stage/BuildIdentity.swift" <<EOF
let binaryDigest = "$binhash"
let plistDigest = "$plisthash"
let helperDigest = "$helperhash"
let scriptDigest = "$(digest "$payload/service.sh")"
EOF
(cd "$stage" && swift ../../Scripts/Icon.swift && iconutil -c icns Ethernet.iconset -o "$resources/Ethernet.icns")
for arch in arm64 x86_64; do
    swiftc -swift-version 5 -O -parse-as-library -target "$arch-apple-macosx14.0" \
        Sources/*.swift "$stage/BuildIdentity.swift" -o "$stage/EtherLink-$arch"
done
lipo -create "$stage/EtherLink-arm64" "$stage/EtherLink-x86_64" -output "$app/Contents/MacOS/EtherLink"
for executable in "$app/Contents/MacOS/EtherLink" "$payload/edimax_driver" "$payload/remove-service"; do
    lipo "$executable" -verify_arch arm64
    lipo "$executable" -verify_arch x86_64
done
codesign --force --sign - --timestamp=none --options runtime "$app"
codesign --verify --deep --strict "$app"
if [[ -e out/EtherLink.app ]]; then mv out/EtherLink.app "$stage/old.app"; fi
mv "$app" out/
mv "$stage/BuildIdentity.swift" out/
echo 'Built out/EtherLink.app'
