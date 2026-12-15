#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

generation="${1:-26}"
case "$generation" in 26|27) ;; *) echo "Usage: $0 [26|27]" >&2; exit 2;; esac

composer="${ICON_COMPOSER_APP:-/Applications/Icon Composer.app}"
renderer="$composer/Contents/Executables/ictool"
if [ ! -x "$renderer" ]; then
    echo "Install Icon Composer 27, or set ICON_COMPOSER_APP to its app path." >&2
    exit 1
fi

output="build/IconPreviews/macOS-$generation"
mkdir -p "$output"
for appearance in Default Dark ClearLight ClearDark TintedLight TintedDark; do
    "$renderer" Resources/AppIcon.icon --export-image \
        --output-file "$output/$appearance.png" --platform macOS \
        --rendition "$appearance" --width 512 --height 512 --scale 1 \
        --design-generation "$generation"
done
echo "Icon previews: $PWD/$output"
