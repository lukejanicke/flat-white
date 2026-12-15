# Flat White

A small native macOS menu bar app that keeps your Mac awake. Swift, AppKit and `/usr/bin/caffeinate`; Sparkle 2 is the only third-party dependency.

Requires **Apple silicon and macOS 13 or later**. Verified on macOS 27.0.1; older macOS versions have not yet been tested. The downloadable release does not support Intel Macs.

## Download and install

1. Download `flat-white-…-macos-arm64.dmg` from [Releases](https://github.com/lukejanicke/flat-white/releases/latest).
2. Open the DMG and drag **Flat White** into **Applications**.
3. Eject the DMG and open Flat White from Applications. Its cup appears in the menu bar; there is no Dock icon.

Xcode and Homebrew are not needed to run the downloaded app. Sparkle is included. A ZIP of the same app is also available: unzip it and drag `Flat White.app` into Applications.

The release is ad-hoc signed, **not Developer ID signed or notarised**. macOS may block its first launch. If you trust the download, follow [Apple's first-open instructions](https://support.apple.com/102445): try opening it, then use **System Settings > Privacy & Security > Open Anyway** if available. Managed Macs may prohibit exceptions.

Each release includes `SHA256SUMS.txt`. Check a downloaded file with `shasum -a 256 flat-white-…-macos-arm64.dmg` and compare the result with its listed checksum.

Quit an existing Flat White before replacing its installed copy. Open the copy in Applications before enabling **Start at login**.

## Clone and build

Building requires Xcode 27 or later, including its asset compiler for the Liquid Glass icon. Open Xcode once to complete its initial setup. No paid developer account or Homebrew installation is needed.

```sh
git clone https://github.com/lukejanicke/flat-white.git
cd flat-white
./scripts/build.sh
open "$HOME/Library/Caches/FlatWhite/Flat White.app"
```

If the active command-line tools point to the standalone Command Line Tools package, prefix the build command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. This selects Xcode for that command without changing the system-wide setting. The `test` task also works with the standalone Command Line Tools package.

The first build downloads Sparkle 2.10.0 from its official release and verifies its pinned SHA-256. Later builds use the cached download. Development builds target the building Mac's architecture and are signed ad hoc.

The signed bundle goes in `~/Library/Caches/FlatWhite/` because synced Documents folders can add Finder metadata that invalidates signing. Override this with `FLAT_WHITE_OUTPUT_DIR` pointing to a local, unsynced directory. Quit that development copy before rebuilding.

```sh
./scripts/build.sh test   # Core logic and real caffeinate lifecycle checks
./scripts/build.sh dmg    # Development DMG: build/Flat White-local.dmg
./scripts/package.sh      # Versioned release DMG, ZIP, notices and checksums
```

Release assets go in `build/release/`. See [RELEASE.md](RELEASE.md) for verification and the version-tag release workflow.

## App icon

`Resources/AppIcon.icon` is the editable Liquid Glass design for Icon Composer 27. It keeps the enlarged cup and saucer, with a cream background and brown foreground in the default appearance and a cream foreground in the dark appearance. Open that file in Icon Composer to adjust the material and colours.

Render all six appearances with the installed Icon Composer renderer:

```sh
./scripts/preview-icon.sh 26   # macOS Tahoe rendering
./scripts/preview-icon.sh 27   # macOS 27 rendering
```

The PNG previews go in `build/IconPreviews/macOS-26/` and `build/IconPreviews/macOS-27/`. Set `ICON_COMPOSER_APP` if Icon Composer is installed outside `/Applications`.

The build compiles `Resources/AppIcon.icon` with Xcode's `actool`, bundles the resulting `Assets.car` and fallback `AppIcon.icns`, and merges the generated icon metadata into the app's `Info.plist`. macOS 26 and later can use the adaptive Liquid Glass icon; older versions receive the compiler-generated fallback. Preview PNGs are for inspection and are not used as the app icon.

The transparent foreground can be regenerated from the same SF Symbol and sizing with:

```sh
xcrun swift scripts/Icon.swift Resources/AppIcon.icon/Assets --foreground
```

## Use

- Left-click the cup to activate indefinitely or deactivate. Right-click or Control-click opens the native menu. The outlined cup is inactive; the filled cup is active.
- Choose 15 or 30 minutes, 1, 2, 4 or 8 hours, or Indefinitely. Each choice starts immediately from now. The next ordinary activation is still indefinite. The tooltip and menu show the deadline and remaining time.
- Keep display awake defaults off. Normal activation prevents idle system sleep and allows display sleep. Deactivating only releases Flat White's assertions; it does not force sleep. Manual Sleep and lid closure remain system controlled.
- Deactivate when battery below defaults to 20%, only applies on battery power and is hidden without an internal battery. Exactly at the threshold is allowed. Never disables this rule.
- Deactivate on Low Power Mode defaults on and applies on either power source. Power rules end an existing session and block a new one. Improving conditions never restarts a session.
- Start at login reflects macOS's actual registration state; a mixed mark means approval is needed in System Settings. It defaults off and only opens the app. Activate on launch separately defaults off; when enabled it requests an indefinite session subject to power rules.

Preferences persist; active sessions do not survive relaunch. Timers count time spent asleep and are unaffected by wall-clock changes. Each child watches this app's PID, so quitting or crashing releases its effect. Other apps' sleep assertions are untouched.

Use macOS's **Move focus to status menus** shortcut (usually Control-F8, possibly with Fn), then arrow keys and Return/Space. VoiceOver receives the current state and explicit Show menu / Toggle activation actions. There is no Dock icon, preferences window or routine notification.

## Updates and verification

In-app updates have no configured feed or signing key. **Check for updates…** directs you to GitHub Releases; no placeholder endpoint is contacted. Download and install a new release manually. Background checks default off. Sparkle's eventual installation flow requires an explicit choice and waits for an active session to end.

See [VERIFICATION.md](VERIFICATION.md) for completed checks and untested hardware/UI behavior, and [RELEASE.md](RELEASE.md) for versioning and release verification.

## Licence and third-party assets

Copyright © 2026 Luke Janicke. No source-code licence is granted yet; public availability does not grant permission to reuse or redistribute Flat White's original source or artwork. A source licence can be added in a later update.

Sparkle's complete licence notices are included in the app and release downloads. SF Symbols remain subject to Apple's SDK licence, including its app-icon restriction; see [THIRD-PARTY.md](THIRD-PARTY.md).
