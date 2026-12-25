#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=out/EtherLink.app
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="EtherLink-$version-macOS-universal.dmg"
stage=$(mktemp -d "$PWD/out/dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/image"
ditto --norsrc --noextattr "$app" "$stage/image/EtherLink.app"
ln -s /Applications "$stage/image/Applications"
cp docs/Install.txt "$stage/image/Install.txt"
codesign --verify --strict --deep --all-architectures "$stage/image/EtherLink.app"
hdiutil create -quiet -volname EtherLink -fs HFS+ -format UDZO -srcfolder "$stage/image" "$stage/$name"
mv "$stage/$name" out/
(cd out && shasum -a 256 "$name" > "$name.sha256")
echo "Built out/$name"
