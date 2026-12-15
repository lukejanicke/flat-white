#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

task="${1:-build}"
case "$task" in build|test|dmg) ;; *) echo "Usage: $0 [build|test|dmg]" >&2; exit 2;; esac
if [ "$task" != test ] && ! xcrun --find actool >/dev/null 2>&1; then
    echo "Building the Liquid Glass icon requires Xcode 27. Install and open Xcode, then set DEVELOPER_DIR to its Contents/Developer directory if needed." >&2
    exit 1
fi
mkdir -p build
target="$(uname -m)-apple-macosx13.0"
compiler=(xcrun swiftc -swift-version 5 -target "$target" -O)
"${compiler[@]}" -parse-as-library -emit-module -emit-library -static \
    -module-name FlatWhiteCore Sources/FlatWhiteCore/*.swift \
    -emit-module-path build/FlatWhiteCore.swiftmodule -o build/libFlatWhiteCore.a

if [ "$task" = test ]; then
    "${compiler[@]}" -I build -L build -lFlatWhiteCore -framework IOKit \
        Tests/main.swift -o build/FlatWhiteChecks
    exec build/FlatWhiteChecks
fi

sparkle_version=2.10.0
sparkle_sha256=c2bf58aa8387266ac179357b1415d6f2635f044da8be41042af32425dae6da0c
archive="build/Sparkle-$sparkle_version.tar.xz"
if [ ! -f "$archive" ]; then
    curl --fail --location --retry 2 \
        "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz" \
        -o "$archive.partial"
    mv "$archive.partial" "$archive"
fi
echo "$sparkle_sha256  $archive" | shasum -a 256 -c -
vendor="build/Sparkle-$sparkle_version"
if [ ! -d "$vendor/Sparkle.framework" ]; then
    mkdir -p "$vendor"
    tar -xf "$archive" -C "$vendor"
fi

# iCloud/File Provider may continually re-add FinderInfo inside Documents.
# Keep the signed bundle outside synced folders; source and downloads stay here.
output="${FLAT_WHITE_OUTPUT_DIR:-$HOME/Library/Caches/FlatWhite}"
mkdir -p "$output"
output="$(cd "$output" && pwd)"
app="$output/Flat White.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
"${compiler[@]}" -I build -L build -lFlatWhiteCore -F "$vendor" \
    -framework AppKit -framework IOKit -framework ServiceManagement -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Sources/FlatWhite/*.swift -o "$app/Contents/MacOS/FlatWhite"
cp Resources/Info.plist "$app/Contents/Info.plist"
ditto "$vendor/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp "$vendor/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
for notice in LICENSE THIRD-PARTY.md; do
    if [ -f "$notice" ]; then cp "$notice" "$app/Contents/Resources/"; fi
done
xcrun actool --compile "$app/Contents/Resources" \
    --output-format human-readable-text --warnings --notices \
    --app-icon AppIcon --output-partial-info-plist "$PWD/build/AppIcon-info.plist" \
    --platform macosx --target-device mac --minimum-deployment-target 13.0 \
    "$PWD/Resources/AppIcon.icon"
/usr/libexec/PlistBuddy -c "Merge build/AppIcon-info.plist" "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
# Local ad-hoc signing needs no account or paid membership. Release signing is separate.
# Clear copied metadata only on this generated bundle.
xattr -cr "$app"
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built: $app"

if [ "$task" = dmg ]; then
    stage="$(mktemp -d "$output/dmg.XXXXXX")"
    trap 'rm -rf -- "$stage"' EXIT
    ditto --norsrc --noextattr "$app" "$stage/Flat White.app"
    codesign --verify --deep --strict "$stage/Flat White.app"
    ln -s /Applications "$stage/Applications"
    dmg="${FLAT_WHITE_DMG_PATH:-$PWD/build/Flat White-local.dmg}"
    mkdir -p "$(dirname "$dmg")"
    hdiutil create -volname "Flat White" -srcfolder "$stage" -format UDZO -ov "$dmg"
    hdiutil verify "$dmg"
    echo "Local disk image: $dmg"
fi
