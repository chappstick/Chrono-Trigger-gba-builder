#!/usr/bin/env bash
# Build all five variants (see README, "Which build should I pick?") into
# out/chrono-trigger-gba-builds/, with a guide, from your own cartridge dump.
# usage: ./build-all.sh --rom PATH [--bios PATH] [-j N]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROM="" extra=()
while [ $# -gt 0 ]; do
    case "$1" in
        --rom) ROM="$2"; shift 2 ;;
        --bios|-j) extra+=("$1" "$2"); shift 2 ;;
        -h|--help) sed -n 2,4p "$0"; exit 0 ;;
        *) echo "build-all: unknown option $1" >&2; exit 2 ;;
    esac
done
[ -n "$ROM" ] || { echo "usage: ./build-all.sh --rom PATH [--bios PATH] [-j N]" >&2; exit 2; }

DEST="$HERE/out/chrono-trigger-gba-builds"
mkdir -p "$DEST"

build() {   # build NAME build.sh-options...
    local name="$1"; shift
    echo
    echo "######## $name"
    "$HERE/build.sh" --rom "$ROM" ${extra[@]+"${extra[@]}"} "$@" --out "$DEST/$name.gba"
}

# The experimental source tree is built once, then the stable one is reused
# for the other four (only the packing differs between them).
build "1 - RG35XX SP - fastest (recommended)" --profile handheld --bright --experimental
build "2 - RG35XX SP - bright"                --profile handheld --bright
build "3 - RG35XX SP - original colours"      --profile handheld
build "4 - fast cartridge only"               --profile fast-rom
build "5 - compatible (any emulator)"         --profile compatible
rm -f "$DEST"/*.gba.build

cp "$HERE/docs/builds-guide.txt" "$DEST/READ ME.txt"
echo
echo "done: $DEST"
echo "These files contain data from your cartridge: keep them for yourself, don't share them."
