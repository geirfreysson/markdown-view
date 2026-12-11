#!/bin/bash
# pi is about 100 MB per processor, so each download carries only one:
# build/release/<arch>/Markdown View.app, ad hoc signed. Nested signatures are preserved.
set -euo pipefail
cd "$(dirname "$0")/.."
app='build/Markdown View.app'
rm -rf build/release
for folder in "$app/Contents/Resources/pi"/*/; do
    architecture="$(basename "$folder")"
    variant="build/release/$architecture/Markdown View.app"
    mkdir -p "build/release/$architecture"
    ditto "$app" "$variant"
    for other in "$variant/Contents/Resources/pi"/*/; do
        [[ "$(basename "$other")" == "$architecture" ]] || rm -rf "$other"
    done
    codesign --force --sign - "$variant"
done
