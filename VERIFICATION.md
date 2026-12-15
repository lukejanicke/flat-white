# Verification

## Public release preparation — 4 October 2026

Version 0.1.0, build 1. Apple silicon, macOS 27.0.1, Xcode 27.0 / Swift 6.4. Minimum build target remains macOS 13.

- All **13 automated checks passed**, including real caffeinate assertion ownership, child replacement, unexpected exit and cleanup after a parent crash.
- The release DMG and ZIP both passed app and nested-binary signature verification, metadata and update-default checks, arm64 coverage, bundled notices and dependency inspection. No libraries are loaded from Homebrew or another local non-system path.
- The DMG passed checksum verification and a read-only mount confirmed its Applications shortcut. The ZIP was extracted into a fresh temporary directory for the same app checks.
- Both packages retain the compiled Liquid Glass icon catalog and ICNS fallback. The editable icon artwork and design are unchanged.
- Version-tag validation accepts `v0.1.0` and rejects a mismatched `v1.0.0` before publication. Generated release-file checksums match.
- The installed app in `/Applications/Flat White.app` was left running. Release packaging uses an isolated temporary output and does not replace the installed copy.

The historical UI/hardware limitations below remain applicable. This preparation does not verify older macOS versions, Intel execution, clean-Mac Gatekeeper approval, real sleep/wake, battery transitions, login after logout or an actual Sparkle upgrade.

## Local milestone — September 2026

Environment: 20 September 2026, Apple Silicon, macOS 26.6.2. Initial verification used Apple Command Line Tools with Swift 6.3.3; the Liquid Glass build and all 13 checks were subsequently verified with Xcode 27.0 (27A266a), Swift 6.4. Deployment target: macOS 13. Native builds use `swiftc` directly; the check executable does not require Xcode's XCTest runner.

## Automated checks

Result: **13 passed, 0 failed**. `./scripts/build.sh test` runs these checks with isolated preferences:

- Saved preferences, specified defaults and an invalid stored battery threshold.
- Every battery threshold, strict below behavior, AC bypass, Never and no-battery logic.
- Low Power Mode on battery and AC, including disabling its rule.
- Every duration, replacement from now and indefinite activation after a timed session.
- Exact timer expiry and a simulated elapsed sleep gap.
- Power-triggered termination, blocked activation, no automatic resumption and changing the threshold mid-session.
- Deferred update installation that runs once after inactivity.
- Missing executable and unexpected child exit.
- Live IOKit assertions: idle system sleep only by default; display sleep prevention when enabled.
- Child replacement and stopping leave a separate assertion-owning process untouched.
- Killing a separate parent with SIGKILL causes its caffeinate child and assertions to disappear.

The process checks start short-lived assertions on this Mac, without changing system power settings. They operate only on their own PIDs.

## Bundle and packaging

- App sources compile; the bundle passes plist validation and deep, strict ad-hoc signature verification.
- The bundled executable launches and stays running without startup errors. Sparkle loads from its embedded framework.
- `LSUIElement` is enabled, and no update feed or key is present. Update checks and profiling default off; automatic installation is disallowed.
- The local DMG passes `hdiutil verify`. A read-only mount also verified the contained app's signature, Applications shortcut, Sparkle license and update defaults; the volume was then detached.

## Liquid Glass icon

- Icon Composer 27 renders all six appearances for design generations 26 and 27. The default, dark, clear and tinted previews were visually inspected; the editable source is `Resources/AppIcon.icon`.
- Xcode 27's `actool` compiles the layered source into `Assets.car` and a fallback `AppIcon.icns`, targeting macOS 13. The build merges its generated `CFBundleIconName` and `CFBundleIconFile` metadata into `Info.plist`.
- The rebuilt app at `~/Library/Caches/FlatWhite/LiquidGlass/Flat White.app` passes plist validation and deep, strict ad-hoc signature verification. Inspection of its compiled catalog confirms the default, dark and tintable icon stacks, each containing the background and foreground layers.
- macOS Icon Services successfully rendered the icon from that app bundle. The rendered result and bundled ICNS fallback were visually inspected. Rendering on older macOS versions has not been tested.
- During final housekeeping, the Liquid Glass app was observed running from `~/Library/Caches/FlatWhite/LiquidGlass/Flat White.app`. It was left running. The standard output at `~/Library/Caches/FlatWhite/Flat White.app` and `build/Flat White-local.dmg` were subsequently rebuilt with the same source and layered icon.

## Housekeeping checkpoint

### Icon refresh — 21 September 2026

- Opened the existing `Resources/AppIcon.icon` in Icon Composer 27 and confirmed its native Liquid Glass settings: layer effects enabled, automatic specular highlights, 30% translucency and a neutral 50% shadow. The existing artwork and material settings needed no changes.
- Regenerated all six appearances for both macOS design generations 26 and 27, and visually checked representative default, dark, clear and tinted renders in each generation.
- Rebuilt the standard local app and `build/Flat White-local.dmg`. Asset compilation, plist validation, deep strict ad-hoc signature verification and DMG checksum verification passed. The compiled catalog contains default, dark and tintable icon stacks with lighting, specular and translucency settings intact.
- No app behavior changed; the core checks were not rerun for this icon-only verification.

### Original housekeeping — 20 September 2026

- The current local DMG passes `hdiutil verify`. A read-only mount verified the packaged app's signature, icon metadata, compiled layered assets, Sparkle license and Applications shortcut before detaching the volume.
- Temporary icon experiments, superseded flat icon exports, the unused Swift Package Manager `.build` directory and old DMG staging folders were moved to Trash. The editable icon, final previews, verification renders and cached Sparkle dependency were retained.
- The `dmg` build now removes its temporary staging directory on exit. A complete packaging run verified this cleanup.
- No application behavior changed during housekeeping. The 13 passing checks above remain the latest automated test result.

## Not yet verified

Mouse click routing, native menu appearance, keyboard navigation, VoiceOver, tooltip layout and light/dark interface rendering still need systematic hands-on verification. The initial automated UI inspection was blocked by a locked Mac. Icon Composer previews and app-icon rendering were verified separately as described above.

Also untested: actual sleep/wake and lid closure, real battery discharge / AC transitions / Low Power Mode changes, login-item registration and login after logout, macOS 13–25, Intel execution and a real Sparkle download/install/relaunch. The timer and power policies were checked with injected time and power snapshots; that is not a substitute for these hardware checks.

Suggested hands-on pass: left-click twice; right-click and Control-click without changing state; activate for 15 minutes then replace with 30; toggle Keep display awake; check the menu with keyboard and VoiceOver; quit while active. Then separately verify sleep/wake, each power rule and Start at login on a suitable test session. Restore all preferences to their stated defaults afterwards.
