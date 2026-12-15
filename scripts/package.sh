#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
if [[ ! "$version" =~ ^0\.[0-9]+\.[0-9]+$ ]]; then
    echo 'Release versions must use 0.X.X numbering.' >&2
    exit 1
fi
if [ "$(uname -m)" != arm64 ]; then
    echo 'The current release supports Apple silicon only.' >&2
    exit 1
fi
release="$PWD/build/release"
mkdir -p "$release" "$HOME/Library/Caches/FlatWhite"
output=$(mktemp -d "$HOME/Library/Caches/FlatWhite/release.XXXXXX")
trap 'rm -rf -- "$output"' EXIT
name="flat-white-$version-macos-arm64"
FLAT_WHITE_OUTPUT_DIR="$output" FLAT_WHITE_DMG_PATH="$release/$name.dmg" ./scripts/build.sh dmg
ditto --norsrc --noextattr -c -k --keepParent "$output/Flat White.app" "$release/$name.zip"
cp THIRD-PARTY.md "$release/THIRD-PARTY.md"
cp "$output/Flat White.app/Contents/Resources/Sparkle-LICENSE.txt" "$release/Sparkle-LICENSE.txt"
python3 scripts/release-notes.py "v$version" "$release/RELEASE_NOTES.md"
(
    cd "$release"
    shasum -a 256 "$name.dmg" "$name.zip" THIRD-PARTY.md Sparkle-LICENSE.txt > SHA256SUMS.txt
    shasum -a 256 -c SHA256SUMS.txt
)
echo "Release assets: $release"
