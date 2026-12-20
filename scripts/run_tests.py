#!/usr/bin/env python3
"""Play the upstream project's test recordings on a GBA build made by build.sh.

Each recording is played twice by the upstream runner (targets/gba/host/run.py):
once by the native PC program and once by the GBA build inside mGBA, headless.
A recording passes when both end in the same game state and save data. For each
one this also reports the speed (GBA frames per game frame; 1.0 is full speed)
and any audio dropouts beyond the short gap at power-on.
"""
import argparse
import concurrent.futures as cf
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent

QUICK = ["movies/title-start.ctm", "movies/new-game.ctm", "movies/fair.ctm",
         "movies/gato-battle.ctm", "movies/saves/events-death-peak.ctm",
         "movies/saves/battle-motherbrain.ctm"]


def read_build_info(image):
    info = {}
    path = Path(str(image) + ".build")
    if not path.exists():
        sys.exit(f"test: {path} is missing; test an image made by build.sh")
    for line in path.read_text().splitlines():
        key, _, value = line.partition("=")
        info[key] = value
    return info


def mgba_prefix(work):
    """run.py wants an install prefix with lib/libmgba.so*; distributions put
    the library elsewhere, so make one out of links."""
    candidates = (glob.glob("/usr/lib/*/libmgba.so*") + glob.glob("/usr/lib/libmgba.so*") +
                  glob.glob("/usr/local/lib/libmgba.so*") + glob.glob("/opt/homebrew/lib/libmgba*.dylib") +
                  glob.glob("/usr/local/lib/libmgba*.dylib"))
    if not candidates:
        sys.exit("test: libmgba not found; install mGBA's library and headers (README, Requirements)")
    lib = Path(candidates[0])
    include = Path("/opt/homebrew/include") if str(lib).startswith("/opt/homebrew") else lib.parent.parent / "include"
    if not (include / "mgba").exists():
        include = Path("/usr/include")
    prefix = work / "mgba-prefix"
    (prefix / "lib").mkdir(parents=True, exist_ok=True)
    link = prefix / "lib" / ("libmgba.so" if lib.suffix != ".dylib" else lib.name)
    if not link.exists():
        link.symlink_to(lib)
    if not (prefix / "include").exists():
        (prefix / "include").symlink_to(include)
    return prefix


def run_one(movie, src, prefix, pack_flags, scratch, own_time):
    name = movie.replace("movies/", "").replace("/", "_").removesuffix(".ctm")
    # Each run packs its own image, so runs side by side never share a file.
    work = Path(tempfile.mkdtemp(prefix=name + "-", dir=scratch))
    shutil.copy(src / "build/gba/ct_gba.bin", work)
    shutil.copy(src / "build/gba/script.records", work)
    command = [sys.executable, "targets/gba/host/run.py", "--mgba", str(prefix),
               "--program", str(work / "ct_gba.bin"), "--ct-native", "build/main/ct_native",
               "--rom", "roms/ct-usa.sfc", "--movie", movie] + pack_flags
    if own_time:
        command.append("--own-time")
    done = subprocess.run(command, cwd=src, capture_output=True, text=True)
    log = done.stdout + done.stderr
    (scratch / (name + ".log")).write_text(log)
    shutil.rmtree(work, ignore_errors=True)
    speed = re.findall(r"([0-9.]+) GBA frames each", log)
    ring = re.search(r"sound ring at \S+ (\d+) samples", log)
    silence = re.search(r"(\d+) of silence", log)
    verdict = re.findall(r"^run: .*", log, re.M)
    dropouts = None
    if ring and silence:
        dropouts = max(0, int(silence.group(1)) - int(ring.group(1)) // 2)
    return {"name": name, "ok": done.returncode == 0, "speed": float(speed[-1]) if speed else None,
            "dropouts": dropouts, "verdict": verdict[-1] if verdict else "run: no verdict (see log)"}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("image", help="a .gba made by build.sh")
    ap.add_argument("--all", action="store_true", help="every recording (about an hour on 4 cores)")
    ap.add_argument("--own-time", action="store_true",
                    help="play at the GBA's own pace and compare the places visited instead")
    ap.add_argument("-j", type=int, default=os.cpu_count() or 2, help="recordings at a time")
    args = ap.parse_args()

    info = read_build_info(args.image)
    src = Path(info["SRC"])
    pack_flags = []
    if info.get("PROFILE") == "handheld":
        pack_flags += ["--fast-rom", "--fast-work-ram"]
    elif info.get("PROFILE") == "fast-rom":
        pack_flags += ["--fast-rom"]
    if info.get("BRIGHT") == "1":
        pack_flags += ["--colours", "port-style"]

    scratch = HERE / "out" / "test-logs"
    scratch.mkdir(parents=True, exist_ok=True)
    prefix = mgba_prefix(HERE / "work")
    if args.all:
        movies = sorted(str(Path(p).relative_to(src)) for p in
                        glob.glob(str(src / "movies/**/*.ctm"), recursive=True))
    else:
        movies = QUICK
    print(f"test: {len(movies)} recording(s), {args.j} at a time; logs in {scratch}")

    results = []
    with cf.ThreadPoolExecutor(args.j) as pool:
        futures = [pool.submit(run_one, m, src, prefix, pack_flags, scratch, args.own_time) for m in movies]
        for f in cf.as_completed(futures):
            r = f.result()
            results.append(r)
            mark = "PASS" if r["ok"] else "FAIL"
            speed = f"{r['speed']:.1f}" if r["speed"] else "?"
            print(f"  {mark}  {r['name']:<44} speed {speed:>4}  dropouts {r['dropouts']}")

    passed = sum(r["ok"] for r in results)
    full = sum(1 for r in results if r["speed"] and r["speed"] <= 1.05)
    drops = sum(1 for r in results if r["dropouts"])
    print(f"\ntest: {passed} of {len(results)} passed; {full} at full speed; "
          f"{drops} with audio dropouts")
    for r in sorted(results, key=lambda r: r["name"]):
        if not r["ok"]:
            print(f"  {r['name']}: {r['verdict']}")
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())
