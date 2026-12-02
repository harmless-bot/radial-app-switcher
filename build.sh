#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
stage="$(mktemp -d "$PWD/build/.package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="Radial App Switcher.app"
contents="$stage/$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" "$stage/AppIcon.iconset"
flags=(-Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xswiftc -gnone)
swift build -c release "${flags[@]}" --product RadialAppSwitcher
native="$(swift build -c release --show-bin-path)/RadialAppSwitcher"
cp "$native" "$contents/MacOS/RadialAppSwitcher"
if [[ "${1:-}" == "--universal" ]]; then
    case "$(uname -m)" in
        arm64) cross=x86_64 ;;
        x86_64) cross=arm64 ;;
        *) echo "Unsupported build architecture" >&2; exit 1 ;;
    esac
    target=(--triple "$cross-apple-macosx15.0" --scratch-path "$PWD/build/swift-$cross")
    swift build -c release "${target[@]}" "${flags[@]}" --product RadialAppSwitcher
    alternate="$(swift build -c release "${target[@]}" --show-bin-path)/RadialAppSwitcher"
    xcrun lipo -create "$native" "$alternate" -output "$contents/MacOS/RadialAppSwitcher"
fi
xcrun strip -S "$contents/MacOS/RadialAppSwitcher"
cp Packaging/Info.plist "$contents/"
cp LICENSE "$contents/Resources/"
cp Sources/RadialAppSwitcher/Artwork/*.jpg "$contents/Resources/"
resources="$(dirname "$native")/RadialAppSwitcher_RadialAppSwitcher.bundle"
cp "$resources/RingGlass.metallib" "$contents/Resources/"
swift Packaging/Icon.swift "$stage/AppIcon.iconset"
iconutil -c icns "$stage/AppIcon.iconset" -o "$contents/Resources/AppIcon.icns"
plutil -lint "$contents/Info.plist"
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" "$stage/$app"
codesign --verify --deep --strict "$stage/$app"
if [[ -d "build/$app" ]]; then mv "build/$app" "$stage/previous.app"; fi
if ! mv "$stage/$app" "build/$app"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "build/$app"; fi
    exit 1
fi
printf '%s\n' "$PWD/build/$app"
