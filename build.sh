#!/usr/bin/env bash
# Build a GBA image of the chrono-trigger-reimplemented project from your own
# cartridge dump. Nothing from the cartridge is stored in this repository; the
# upstream source is downloaded into work/ and the result goes into out/.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pins.env
source "$HERE/pins.env"

usage() {
    cat <<EOF
usage: ./build.sh --rom PATH [options]

  --rom PATH         your Chrono Trigger (USA) cartridge dump (.sfc), required
  --profile NAME     handheld (default): fast cartridge and work-RAM timing, for
                       emulators (mGBA) and good flash carts
                     fast-rom: fast cartridge timing only, for setups that
                       crash with handheld
                     compatible: default timing, works everywhere
  --bright           brighter, more saturated colours for small handheld screens
  --experimental     also apply the upstream speed-up branches that are not
                       merged yet (faster, less reviewed; see README)
  --bios PATH        your own GBA BIOS dump, to put the boot logo in the header
                       (needed only on a real GBA without a header-patching cart)
  --out FILE         output path (default: out/ct-<profile>[-bright][-exp].gba)
  -j N               parallel build jobs (default: number of CPUs)
EOF
}

ROM="" PROFILE=handheld BRIGHT=0 EXPERIMENTAL=0 BIOS="" OUT="" JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)"
while [ $# -gt 0 ]; do
    case "$1" in
        --rom) ROM="$2"; shift 2 ;;
        --profile) PROFILE="$2"; shift 2 ;;
        --bright) BRIGHT=1; shift ;;
        --experimental) EXPERIMENTAL=1; shift ;;
        --bios) BIOS="$2"; shift 2 ;;
        --out) OUT="$2"; shift 2 ;;
        -j) JOBS="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "build: unknown option $1" >&2; usage >&2; exit 2 ;;
    esac
done
[ -n "$ROM" ] || { usage >&2; exit 2; }
[ -f "$ROM" ] || { echo "build: no file at $ROM" >&2; exit 2; }
case "$PROFILE" in handheld|fast-rom|compatible) ;; *) echo "build: unknown profile $PROFILE" >&2; exit 2 ;; esac
ROM="$(cd "$(dirname "$ROM")" && pwd)/$(basename "$ROM")"
[ -z "$BIOS" ] || BIOS="$(cd "$(dirname "$BIOS")" && pwd)/$(basename "$BIOS")"

missing=()
for tool in git cmake ninja python3 arm-none-eabi-gcc cc; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if [ ${#missing[@]} -gt 0 ]; then
    echo "build: missing tools: ${missing[*]} (see README, Requirements)" >&2
    exit 1
fi

variant=stable
[ "$EXPERIMENTAL" = 1 ] && variant=experimental
SRC="$HERE/work/upstream-$variant"

echo "== getting the upstream source ($variant)"
if [ ! -d "$SRC/.git" ]; then
    mkdir -p "$HERE/work"
    git clone -q "$UPSTREAM_URL" "$SRC"
fi
git -C "$SRC" fetch -q origin main
git -C "$SRC" checkout -q --detach "$UPSTREAM_MAIN"
if [ "$EXPERIMENTAL" = 1 ]; then
    for branch in $EXPERIMENTAL_BRANCHES; do
        git -C "$SRC" fetch -q origin "$branch" || {
            echo "build: upstream branch $branch is gone; build without --experimental" >&2; exit 1; }
    done
    for commit in $EXPERIMENTAL_COMMITS; do
        git -C "$SRC" -c user.name=ct-gba-builder -c user.email=builder@localhost \
            cherry-pick --allow-empty -x "$commit" >/dev/null || {
            git -C "$SRC" cherry-pick --abort 2>/dev/null || true
            echo "build: commit $commit no longer applies; build without --experimental" >&2; exit 1; }
    done
fi

echo "== checking your cartridge"
(cd "$SRC" && python3 tools/rom.py stage "$ROM")

echo "== building the native program (used to prepare the scripts)"
cmake -S "$SRC" -B "$SRC/build/main" -G Ninja -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build "$SRC/build/main" -j "$JOBS" --target ct_native

echo "== building the GBA program"
cmake -S "$SRC/targets/gba" -B "$SRC/build/gba" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$SRC/targets/gba/toolchain/toolchain.cmake" >/dev/null
cmake --build "$SRC/build/gba" -j "$JOBS"

echo "== preparing the event scripts from your cartridge"
"$SRC/build/main/ct_native" --rom "$SRC/roms/ct-usa.sfc" --headless \
    --script-records "$SRC/build/gba/script.records" | tail -n 1

pack_args=()
[ "$PROFILE" = handheld ] && pack_args+=(--fast-rom --fast-work-ram)
[ "$PROFILE" = fast-rom ] && pack_args+=(--fast-rom)
[ "$BRIGHT" = 1 ] && pack_args+=(--profile port-style)
[ -n "$BIOS" ] && pack_args+=(--bios "$BIOS")

if [ -z "$OUT" ]; then
    name="ct-$PROFILE"
    [ "$BRIGHT" = 1 ] && name+="-bright"
    [ "$EXPERIMENTAL" = 1 ] && name+="-exp"
    OUT="$HERE/out/$name.gba"
fi
mkdir -p "$(dirname "$OUT")"

echo "== packing"
python3 "$SRC/targets/gba/host/pack.py" --program "$SRC/build/gba/ct_gba.bin" --out "$OUT" \
    --script-records "$SRC/build/gba/script.records" ${pack_args[@]+"${pack_args[@]}"}

# Remember how this image was made, for test.sh.
cat > "$OUT.build" <<EOF
SRC=$SRC
PROFILE=$PROFILE
BRIGHT=$BRIGHT
EXPERIMENTAL=$EXPERIMENTAL
EOF

echo
echo "done: $OUT"
echo "This file contains data from your cartridge: keep it for your own use, don't share it."
