#!/bin/bash
# Pinned, checksum-verified Mermaid for diagrams. Output: build/mermaid/.
set -euo pipefail
cd "$(dirname "$0")/.."
version=12.4.1
checksum=451500a73f3f24f6c973ba489dd12cdefa393511d14c3425037b5ba022a34dd6
archive="build/deps/mermaid-$version.tgz"
mkdir -p build/deps
if ! echo "$checksum  $archive" | shasum -a 256 --check --status 2>/dev/null; then
    curl --fail --location --silent --show-error --retry 3 "https://registry.npmjs.org/mermaid/-/mermaid-$version.tgz" -o "$archive"
    echo "$checksum  $archive" | shasum -a 256 --check --status || { echo "Checksum mismatch: $archive" >&2; exit 1; }
fi
staging="$(mktemp -d build/mermaid-staging.XXXXXX)"
tar -xzf "$archive" -C "$staging" package/dist/mermaid.min.js package/LICENSE package/THIRD_PARTY_NOTICES
mkdir -p "$staging/mermaid/licenses"
mv "$staging/package/dist/mermaid.min.js" "$staging/mermaid/mermaid.min.js"
mv "$staging/package/LICENSE" "$staging/mermaid/licenses/Mermaid.txt"
mv "$staging/package/THIRD_PARTY_NOTICES" "$staging/mermaid/licenses/Mermaid-third-party-notices.txt"
rm -rf build/mermaid; mv "$staging/mermaid" build/mermaid; rm -rf "$staging"
echo "Vendored Mermaid $version."
