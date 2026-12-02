#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh --universal
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Packaging/Info.plist)"
name="RadialAppSwitcher-$version.dmg"
stage="$(mktemp -d "$PWD/build/.disk-image.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/volume"
ditto --norsrc --noextattr "build/Radial App Switcher.app" "$stage/volume/Radial App Switcher.app"
ln -s /Applications "$stage/volume/Applications"
hdiutil create -quiet -srcfolder "$stage/volume" -volname "Radial App Switcher" -format UDZO "$stage/$name"
hdiutil verify -quiet "$stage/$name"
mv -f "$stage/$name" "build/$name"
(cd build && shasum -a 256 "$name" > "$name.sha256")
printf '%s\n' "$PWD/build/$name"
