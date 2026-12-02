# Radial App Switcher

Switch apps from a glass ring at your pointer. Hold **Fn / Globe**, aim at an app icon, and release. Double-tap the trigger to keep the ring open while you choose an app.

[Download for macOS](https://github.com/harmless-bot/radial-app-switcher/releases/latest)

## How it works

- The ring draws one animated slice per visible app. Four apps get four slices. Larger lists use two rings when needed so the icons stay readable.
- Scroll or use Page Up and Page Down for more apps. Type to search, press Tab to include installed apps, or use the arrow keys and Return to choose by keyboard.
- Release in the center or outside the rim to cancel. Esc closes the ring from anywhere.
- **Control + Option + Space** opens the same ring. Settings also offer Right Option and Right Command as hold and double-tap triggers.
- The ring uses real app icons, an elastic glass rim, and a spring close before switching. Use **Play Motion** in Settings to see the rim bend and the glass refract behind it. Choose the size, labels, material, app order, starting list, and gesture timing there. The app respects macOS Reduce Motion and Reduce Transparency.

## Install

1. Download the DMG and drag **Radial App Switcher** to Applications.
2. Open it and find its icon in the menu bar.
3. To use the shortcuts over other apps, enable **Radial App Switcher** in **System Settings → Privacy & Security → Accessibility**, then click **Check Again** in the app.

The universal DMG contains Apple silicon and Intel builds for macOS 15 or later. It uses an ad-hoc signature, so macOS may block a downloaded copy. You can build locally with Xcode using the commands below.

The app reads running and installed apps locally. It keeps only an in-memory list of recent app activations, stores preferences locally, and uses no account or network service.

## Build

Use Xcode with the macOS 26 SDK or newer and the Metal Toolchain.

```sh
swift test -c release
./build.sh
open "build/Radial App Switcher.app"
```

Run `./release.sh` to package a universal DMG. Verify the release download with `shasum -a 256 -c RadialAppSwitcher-1.0.0.dmg.sha256` from the folder containing both files.

[MIT License](LICENSE)
