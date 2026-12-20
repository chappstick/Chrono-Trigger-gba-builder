# Chrono-Trigger-gba-builder

I wanted to have chrono trigger on my gba, so Claude helped me do it, I wanted to share it so others could do the same.

<p align="center">
  <img src="docs/images/rg35xxsp-house.jpg" alt="The GBA build running on an Anbernic RG35XX SP: the opening scene with a dialog box" height="360">
  <img src="docs/images/rg35xxsp-fair.jpg" alt="The GBA build running on an Anbernic RG35XX SP: walking through the Millennial Fair" height="360">
</p>
<p align="center"><em>The fastest build running on an Anbernic RG35XX SP with the mGBA core.</em></p>

Build a playable Game Boy Advance version of Chrono Trigger from **your own
SNES cartridge dump**, tuned for handhelds such as the Anbernic RG35XX SP.

This repository is only a set of build scripts. The game itself is
[zdiemer/chrono-trigger-reimplemented](https://github.com/zdiemer/chrono-trigger-reimplemented),
a native C reimplementation with a GBA target. All the real work is theirs;
this builder downloads it, applies a tested set of options, builds it with
your cartridge and checks the result. It is not affiliated with the upstream
project, Square Enix or Nintendo.

**No game data is in this repository, and none may be added.** You supply
your own dump. The `.gba` you build contains data from your cartridge, so keep
it for yourself and don't share it.

## What you get

One command produces a `.gba` that runs in mGBA (including the mGBA core in
RetroArch, muOS, Knulli and similar handheld systems) and on flash carts that
patch the header (EZ-Flash, EverDrive).

Tested with the build options below (`--profile handheld --bright --experimental`):

- All 83 of the upstream project's test recordings pass. They run from a new
  game through the late game, most bosses and several endings. In each, the
  GBA build ends in exactly the same game state and save data as the
  project's PC version.
- No audio dropouts in any of them. Music keeps real-time tempo even where
  the game slows down.
- 25 of the 83 run at full speed. The heaviest scenes run at about 30 fps.

## Requirements

- Your own dump of **Chrono Trigger (USA)**, CRC32 `2D206BF7`
  (SHA-1 `de5822f4f2f7a55acb8926d4c0eaa63d5d989312`). The upstream tool checks it
  and refuses anything else.
- Linux or macOS with: `git`, `cmake`, `ninja`, `python3`, a C compiler, and
  the ARM toolchain `arm-none-eabi-gcc` with newlib. Testing also needs mGBA's
  library and headers (`libmgba`).
  - Debian or Ubuntu: `./scripts/install-deps-debian.sh` installs all of it.
  - macOS (Homebrew): `brew install cmake ninja python mgba` plus the
    `arm-none-eabi-gcc` toolchain (the Arm GNU Toolchain or devkitARM).
  - Windows: use WSL with Ubuntu and the Debian script.
- About 2 GB of disk space and 10–20 minutes for the first build.

## Build

```sh
git clone https://github.com/chappstick/Chrono-Trigger-gba-builder
cd Chrono-Trigger-gba-builder
./build.sh --rom /path/to/your/chrono-trigger-usa.sfc --bright --experimental
```

The result is `out/ct-handheld-bright-exp.gba`. Copy it to your device's
GBA ROM folder.

Options:

| Option | What it does |
|---|---|
| `--profile handheld` (default) | Faster cartridge and work-RAM timing: about 5% less work on heavy frames. Works in mGBA and on good flash carts; some emulator cores and cheap reproduction carts crash with it. |
| `--profile fast-rom` | Faster cartridge timing only. Use this if the handheld build crashes or shows garbage. |
| `--profile compatible` | Default timing. Works everywhere, including reproduction carts. |
| `--bright` | Brighter, more saturated colours (gamma 0.7, +15% saturation) for small handheld screens. |
| `--experimental` | Also applies two upstream speed-up branches that are not merged yet (`gba-blank-work`, `gba-game-logic-costs`): 5–29% less work in the heaviest scenes. Their authors marked them work in progress; this builder's 83-recording check is the only testing they have had. |
| `--bios PATH` | Your own GBA BIOS dump, so the header carries the boot logo. Needed only for a real GBA with a cart that doesn't patch the header. |

The upstream commits are pinned in `pins.env`, so everyone builds the same
thing. If an experimental branch disappears upstream, build without
`--experimental`.

## Which build should I pick?

`./build-all.sh --rom /path/to/your/dump.sfc` makes all five into
`out/chrono-trigger-gba-builds/`, with a `READ ME.txt` that says which is
which. To make just one, use the `build.sh` options in the table.

| Build | `build.sh` options | Use it when |
|---|---|---|
| 1 - RG35XX SP - fastest (recommended) | `--bright --experimental` | Playing on a handheld with the mGBA core. Fastest; includes the unmerged speed-ups. |
| 2 - RG35XX SP - bright | `--bright` | Build 1 misbehaves somewhere: same, without the experimental speed-ups. |
| 3 - RG35XX SP - original colours | (none) | You prefer the SNES's original, darker colours. |
| 4 - fast cartridge only | `--profile fast-rom` | Builds 1–3 crash on your emulator core or flash cart (the fast work-RAM setting). |
| 5 - compatible (any emulator) | `--profile compatible` | Anything else fails, or a cheap reproduction cart. Slowest. |

Builds 1 and 2 passed all 83 test recordings with clean audio. 3–5 are the
same program as 2, packed differently.

## Test your build (optional)

```sh
./test.sh out/ct-handheld-bright-exp.gba          # 6 recordings, a few minutes
./test.sh out/ct-handheld-bright-exp.gba --all    # all 83, about an hour on 4 cores
```

Each recording plays on the PC version and on your `.gba` in mGBA, and the
end states are compared. The summary lists passes, speed (GBA frames per game
frame; 1.0 is full speed) and audio dropouts. Logs go to `out/test-logs/`.

`--own-time` plays the recordings at the GBA's own pace, the way you play by
hand, and compares the places visited. Recorded inputs can drift out of sync
in timing-sensitive scenes this way (wind on Death Peak, an Active Time
battle at slowdown), so a difference there is not necessarily a bug.

## Playing on an RG35XX SP (and similar)

- Use the **mGBA** core. Avoid gpSP; it trades accuracy for speed.
- Controls: the GBA has fewer buttons than the SNES, so the build maps them:

  | GBA | SNES |
  |---|---|
  | L or R held + A | X (opens the menu) |
  | L or R held + B | Y |
  | L + R together | run from a battle |

  The device's own X and Y buttons do nothing, because the GBA core doesn't
  pass them through.
- In-game saves go to the core's save file. Keep a few save slots in rotation.

## Known limitations

These come from the upstream project's GBA target as it stands:

- Slowdown in heavy scenes: battles often run at 35–50 fps; Death Peak, some
  menus and some story scenes at about 30 fps.
- The SNES picture is cropped to the GBA's 240×160 screen, so menu and battle
  window edges are cut off.
- Some graphics effects are approximated: tile priority where the GBA has
  fewer layers, some colour blending.
- Music is mixed at about 10.5 kHz, 8-bit, with no echo or pitch modulation,
  so it sounds softer and drier than the SNES.
- The tests cover stretches of the game, not one continuous playthrough. Report
  problems you find in areas between them to the upstream project.

## Updating

When the upstream project moves on, update `UPSTREAM_MAIN` (and the
experimental commits, or drop them once merged) in `pins.env`, rebuild, and
run `./test.sh --all` before sharing the new pins.

## Credits

This builder stands on other people's work:

- **[zdiemer/chrono-trigger-reimplemented](https://github.com/zdiemer/chrono-trigger-reimplemented)**:
  the reimplementation and its GBA target, which is the game you build, plus
  the packing tool, the mGBA test runner and the test recordings this builder
  uses. The two `--experimental` speed-ups are their unmerged branches.
- **[ThisIsAkill/ChronoRET](https://github.com/ThisIsAkill/ChronoRET)**: a
  matching disassembly of the SNES game, studied while working out how a GBA
  port could be done.
- **[grabbiel/chrono](https://github.com/grabbiel/chrono)** (ChronoForge): a
  reverse-engineering toolkit for the game, including its sound driver,
  studied for the same reason.
- **[mGBA](https://mgba.io)**: the emulator, whose library runs the tests and
  whose core plays the result on handhelds.
- The Arm GNU toolchain and newlib, CMake and Ninja, which do the building.

Chrono Trigger is © Square Enix. This project is unofficial, includes none of
the game's data, and isn't affiliated with or endorsed by Square Enix,
Nintendo or any of the projects above.

## License

The scripts and documents here are MIT licensed (see `LICENSE`). The upstream
project has its own terms, and the game belongs to its owners.
