#!/bin/bash
# Pinned, checksum-verified pi agent and the search tools it uses (rg, fd: without them pi
# downloads its own on first launch). Output: build/pi/<arch>/{pi,...,bin/rg,bin/fd}.
set -euo pipefail
cd "$(dirname "$0")/.."
pi_version=1.9.1
rg_version=15.2.0
fd_version=10.5.2
fetch() { # url, sha256: prints the verified archive's path
    local archive="build/deps/${1##*/}"
    if ! echo "$2  $archive" | shasum -a 256 --check --status 2>/dev/null; then
        curl --fail --location --silent --show-error --retry 3 "$1" -o "$archive"
        echo "$2  $archive" | shasum -a 256 --check --status || { echo "Checksum mismatch: $1" >&2; return 1; }
    fi
    printf '%s' "$archive"
}
mkdir -p build/deps build/pi
architectures=
for architecture in arm64 x86_64; do
    [[ " ${ARCH_FLAGS:-} " != *" $architecture "* ]] || architectures+=" $architecture"
done
for architecture in ${architectures:-$(uname -m)}; do
    case "$architecture" in
        arm64) pi_arch=arm64; triple=aarch64-apple-darwin
            pi_sum=583b9dfb0c676e9737961d992ce5b16bf364d3650b7a313fca023d7cf0529339
            rg_sum=3750b2e93f37e0c692657da574d7019a101c0084da05a790c83fd335bad973e4
            fd_sum=81bf98a16d3d7230e4a9123fcede243d71ea31a577113476ed43f1cdf4773162 ;;
        x86_64) pi_arch=x64; triple=x86_64-apple-darwin
            pi_sum=4dd2b4211572806b786c0b556cb7a43effd62b007d7235394df1afcc335cc91f
            rg_sum=af7825fcc69a2afc7a7aea55fc9af90e26421d8f20fe59df32e233c0b8a231c1
            fd_sum=0f02e6000a8c896cd254cf4dccc7da1e604e77a32c6783609eed5e4cb07785e3 ;;
    esac
    destination="build/pi/$architecture"
    stamp="$pi_sum $rg_sum $fd_sum $(shasum -a 256 < packaging/licenses/Pi.txt)"
    [[ "$(cat "build/pi/$architecture.stamp" 2>/dev/null || true)" != "$stamp" ]] || continue
    pi_archive="$(fetch "https://github.com/earendil-works/pi/releases/download/v$pi_version/pi-darwin-$pi_arch.tar.gz" "$pi_sum")"
    rg_archive="$(fetch "https://github.com/BurntSushi/ripgrep/releases/download/$rg_version/ripgrep-$rg_version-$triple.tar.gz" "$rg_sum")"
    fd_archive="$(fetch "https://github.com/sharkdp/fd/releases/download/v$fd_version/fd-v$fd_version-$triple.tar.gz" "$fd_sum")"
    staging="$(mktemp -d build/pi/staging.XXXXXX)"
    tar -xzf "$pi_archive" -C "$staging"
    mkdir -p "$staging/pi/bin" "$staging/pi/licenses" "$staging/rg" "$staging/fd"
    tar -xzf "$rg_archive" --strip-components 1 -C "$staging/rg"
    tar -xzf "$fd_archive" --strip-components 1 -C "$staging/fd"
    for tool in rg fd; do
        cp "$staging/$tool/$tool" "$staging/pi/bin/$tool"
        for notice in "$staging/$tool/"{LICENSE,COPYING,UNLICENSE}*; do
            [[ ! -e "$notice" ]] || cp "$notice" "$staging/pi/licenses/$tool-${notice##*/}"
        done
    done
    cp packaging/licenses/Pi.txt "$staging/pi/licenses/Pi.txt"
    rm -rf "$destination"
    mv "$staging/pi" "$destination"
    rm -rf "$staging"
    printf '%s\n' "$stamp" > "build/pi/$architecture.stamp"
    echo "Vendored pi $pi_version, rg $rg_version, fd $fd_version for $architecture."
done
