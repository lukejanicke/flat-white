# Releases

Flat White uses **0.X.X** versions during early development: `0.minor.patch`. Increment the patch for fixes and small refinements; increment the minor for new features or substantial behavior changes. The first public release is **0.1.0**. Published versions remain fixed; corrections receive a new version.

`Resources/Info.plist` is the app-version source of truth. Increase `CFBundleVersion` for each subsequent release, and keep `CFBundleShortVersionString`, the matching `CHANGELOG.md` entry and Git tag (`v0.1.0`, for example) aligned.

## Distribution

- Public source: [lukejanicke/flat-white](https://github.com/lukejanicke/flat-white).
- Source licence: not yet granted; the owner's existing rights are retained pending a licence choice. Third-party licences continue to apply separately.
- Packaged app: [GitHub Releases](https://github.com/lukejanicke/flat-white/releases/latest).
- Current release architecture: Apple silicon (`arm64`). Minimum build target: macOS 13. Local execution verified on macOS 27.0.1; earlier versions and Intel execution are untested.
- Download formats: a DMG with an Applications shortcut, plus a ZIP of the same app. Sparkle and its complete licence notices are bundled; no Homebrew dependencies are needed.
- Signing: ad hoc, without Developer ID or notarisation. The README documents Apple's first-open procedure.
- App identifier: `local.flatwhite.app`, retained to preserve existing preferences and login-item identity. Keep it stable across releases despite the historical `local` prefix.
- App icon: existing `cup.and.saucer.fill` Liquid Glass design retained at the user's request. Apple's SDK licence applies separately from the source licence; see [THIRD-PARTY.md](THIRD-PARTY.md).

## Build and verify a release

Use an Apple silicon Mac with Xcode 27 or later:

```sh
./scripts/build.sh test
./scripts/package.sh
python3 scripts/verify-package.py build/release/flat-white-0.1.0-macos-arm64.dmg build/release/flat-white-0.1.0-macos-arm64.zip
(cd build/release && shasum -a 256 -c SHA256SUMS.txt)
```

Substitute the current app version in the verification paths. Packaging uses a fresh temporary app bundle outside synced Documents, preserves the editable icon without regenerating it, verifies the pinned Sparkle download, and produces versioned archives, licence notices and checksums in `build/release/`.

Verification checks both archive formats, read-only DMG mounting and its Applications shortcut, app and nested binary signatures, arm64 coverage, version/build metadata, icon resources, bundled notices, update defaults, and absence of external non-system library paths. Hands-on power/login/accessibility checks remain separate; see [VERIFICATION.md](VERIFICATION.md).

## Publish an approved version

The GitHub Actions workflow runs on the Xcode 27 Apple silicon runner. A manual workflow run performs the checks and uploads build artifacts without publishing. A pushed `v…` tag builds, checks, packages and publishes the matching GitHub release. Tags must match the app version and use `v0.X.X` numbering.

Before each release, complete the local checks and review the changelog. Verify the effective Git author and signing identity, the repository owner and the GitHub/SSH authentication separately. Use the system Git identity and 1Password signer as configured, and a plain `github.com` remote; never change global Git configuration.

After the release is authorized, commit the prepared changes with the configured signer, push the source, run the manual hosted preflight, then create and push a signed version tag. Verify the hosted run, published release assets and checksums downloaded from GitHub. The workflow refuses to replace an already published release.

## In-app updates

GitHub release publishing does not configure Sparkle updates. There is currently no appcast URL or EdDSA public key in the app, and no update private key has been created. Update checks and profiling remain disabled by default; automatic installation is disallowed. Use GitHub downloads for updates.

A future Sparkle rollout needs an authorized stable HTTPS feed, update signing keys held in the owner's secret-management setup, and real upgrade testing covering active-session deferral, explicit installation, cancellation, invalid signatures and offline behavior. Developer ID signing, notarisation and a Homebrew tap are also separate future work.
