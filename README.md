# Breath of Fire IV recomp

A native PC port of Breath of Fire IV (PlayStation, US release SLUS-01324),
made by statically recompiling the game's MIPS code to [Odin](https://odin-lang.org/).
The recompiled code runs on a reimplemented PS1 (CPU, GTE, GPU, SPU, CD-ROM,
MDEC, XA, pads, memory cards), with no emulator core and no BIOS image. On
top of that, a quality-of-life layer adds hi-res Vulkan rendering, smooth
60/120/240 Hz motion, a free third-person camera, seamless towns, faster
doors and text, battle and balance options, restored cut content and more.
See [docs/port-changes.md](docs/port-changes.md) for the full list.

**This repository contains no game code or data.** You need your own copy of
the disc. The recompiled code (`port/src/rec`) is generated from it on your
machine by `setup.sh` (`setup.bat` on Windows).

## Building

Requirements:

- Linux (x86-64, tested) or macOS (arm64 and amd64, built and run here; see
  Building on macOS below). The Windows scripts (`setup.bat`,
  `port\build.bat`) are untested.
- [Odin](https://odin-lang.org/) `dev-2026-12` or newer. The port builds on the
  current release; it was pinned to `dev-2026-10` while `dev-2026-12` removed
  `compress.Context_Memory_Input` and `ini.load_map_from_path`'s third return,
  both of which are now migrated.
- SDL2 on Linux and macOS (Windows uses the `SDL2.dll` that ships with Odin)
- about 10 GB of free RAM to build
- for drawing on the GPU: a Vulkan 1.3 driver with dynamic rendering local
  read and 64-bit shader integers and floats (without one the port draws in
  software)
- ps-recomp (its recompiler, the emulated PS1 in its `psx` package, and
  the `core` package: tracing, capture, PNG, environment): a submodule at
  `ps-recomp/`, fetched by `git clone --recursive` or
  `git submodule update --init`; `PS_RECOMP` names another checkout.
  Older commits of this repository pin ps-recomp commits from before its
  history was squashed for release; their submodule does not check out

Steps:

1. Rip your disc as a cue plus raw (2352-byte sector) bin tracks. Put
   `Breath of Fire IV.cue`, `Breath of Fire IV (Track 1).bin` and
   `Breath of Fire IV (Track 2).bin` in the repository root.
2. Run `./setup.sh` (on Windows, `setup.bat` from an
   "x64 Native Tools Command Prompt"). It does the following:
   - builds the tools into `tools/bof4tools` (`tools/build.sh`, or
     `tools\build.bat` on Windows);
   - extracts the disc's files to `disc/` (`bof4tools disc-extract`);
   - checks that the executable is the US release;
   - extracts the code overlays to `overlays/` (`bof4tools emi-extract`);
   - recompiles everything into `port/src/rec` (ps-recomp's recompiler, with
     `tools/recomp.tsv`);
   - builds the port (`port/build.sh`, or `port\build.bat` on Windows,
     which also copies `SDL2.dll` next to `bof4.exe`).
3. Run the port from `port/`: `cd port && ./bof4` (Windows: `cd port`,
   then `bof4`).

The build targets the build machine's CPU (`-microarch:native`). To build a
binary for other machines, set `BOF4_ARCH=x86-64-v3` before running setup.
After the first setup, `port/build.sh` (`port\build.bat`) rebuilds on its
own; `port/build.sh debug` (`port\build.bat debug`) adds debug info.

### Building on macOS

Install Odin `dev-2026-12` or newer (see Requirements; Homebrew's `odin` builds
this port) and SDL2 (`brew install sdl2`), then put
the disc images in the repository root as on Linux and run `sh setup-darwin.sh`.
It runs the same steps as `setup.sh` and builds with `port/build-darwin.sh`,
which leaves out `-microarch` so the binary targets this Mac's CPU family; set
`BOF4_ARCH=apple-m1` (or `apple-m4`, `x86-64-v3`) to pick one.

Vulkan is untested on macOS: there is no MoltenVK driver here, so the port
draws in software. `BOF4_GPU=sw` picks the software rasterizer explicitly.

Only Linux loads rooms ahead in the background, in a `fork()` copy of the game.
Windows has no `fork()`, and on macOS the forked copy inherits SDL's audio
device and feeds the same hardware stream from two processes, which is audible
as stuttering; neither does it. On both, rooms load when the party walks in, as
on the PS1.

### The macOS app

`sh tools/bundle-darwin.sh` builds `build/Breath of Fire IV.app` after setup:
one package with the port binary, the extracted disc and cue, SDL, and the
Vulkan loader and MoltenVK inside `Contents`. Drag it to Applications and
double-click it; nothing beside the `.app` is needed.

- **Vulkan on macOS** needs MoltenVK (`brew install molten-vk vulkan-loader`),
  which the bundle carries so the app works on a machine without it. The
  shaders' only 64-bit floating point was a floor division in `hi_draw.glsl`,
  now exact integer arithmetic, so MoltenVK's lack of `shaderFloat64` no
  longer rules it out; the loader is asked for the portability enumeration the
  macOS driver needs to be seen at all. Verified pixel-identical to the
  software renderer on an Apple M4.
- **Settings and saves** are in
  `~/Library/Application Support/Breath of Fire IV` (`bof4.ini`,
  `bof4_slot1.mcd`, `bof4_slot2.mcd`, `mods/`), not inside the bundle: a
  `.app` under /Applications is often read-only, and a save should survive
  replacing the app with a newer build. The port's log is
  `~/Library/Logs/bof4.log`.
- **Build the disc data from your own disc** (`tools/bof4tools setup`): the
  bundle carries it, so do not share the `.app`.
- `BOF4_APP_NAME` names the app, `BOF4_BUNDLE_ID` its bundle identifier.

The hi-res picture is drawn with Vulkan by default. The environment variable
`BOF4_GPU` picks the renderer: `vk` (Vulkan) or `sw` (the CPU rasterizer,
also `[window] hardware = false` in bof4.ini). With no Vulkan device that
will do, the port draws in software. See
[docs/graphics.md](docs/graphics.md#hardware-renderer).

Settings are in `port/bof4.ini` (written when a setting changes in game;
missing means defaults). Most can also be changed in game, from the
camp menu's Setting > Extras page. Memory cards are
`port/bof4_slot1.mcd` and `port/bof4_slot2.mcd`.

### The Android app

`sh port/build-android.sh` builds the APK at
`android/app/build/outputs/apk/debug/app-debug.apk`: the same recompiled
game, as a NativeActivity hosting `libbof4.so`, with SDL2's Android driver
for the window, input and audio.

```sh
sh port/build-android.sh          # the APK
sh port/build-android.sh native   # only the native library
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

The disc is not in the APK: it is 1.2 GB. Copy `Breath of Fire IV.cue` and
its two `.bin` tracks into the app's external files directory, which the
activity names in a toast on first start:

```
Android/data/dev.bankor.bof4/files/disc/
```

or, with the phone attached:

```sh
adb push "Breath of Fire IV.cue" "Breath of Fire IV (USA) (Track 1).bin" \
    "Breath of Fire IV (USA) (Track 2).bin" \
    /sdcard/Android/data/dev.bankor.bof4/files/disc/
```

The port changes into that directory, so it finds `disc/` and the cue by
relative name exactly as on the desktop. Settings and saves live beside the
disc, in the same external files directory.

The screen has a pad's worth of buttons, drawn as the game's own windows
(khaki stone, the cursor's rose while held) and carrying its icons: a stick
or cross at the bottom left, four buttons in a diamond at the bottom right
(OK at its foot, BACK to its right), a button in each top corner and a
shoulder beside each. They keep their places on every screen; one the
screen has no use for shows faded.

- **Field**: the stick walks (past about half its reach to run); drag
  elsewhere to turn the camera, tap a spot to walk there, tap a person to
  walk up and talk. OK reads TALK, CHECK or ACT while Confirm would do
  something, and is faded otherwise; SKILL and MENU sit in the diamond, SWAP
  (who leads) at the top right with a party, and the TURN shoulders turn the
  camera on maps that allow it. The objective is in the camp menu's Journal.
- **Minimap** (top left): a tap opens it large: drag, pinch or + and - to
  look around, tap a spot to walk there. HIDE turns the minimap off, and MAP
  brings it back.
- **World map**: the stick walks; OK reads ENTER on a place, LOOK at a
  road's "?" or "!"; CAMP and MENU sit in the diamond. MAP opens the
  zoomed-out map: the stick moves about it, the PREV and NEXT shoulders jump
  between places, and with Shift learned OK travels.
- **Talk and scenes**: tap anywhere to go on; hold FAST to hurry them, with
  the sound off.
- **Movies and splashes**: tap to skip.
- **Title and memory cards**: tap what you want, or steer with the cross and
  OK; a save file takes a first tap to show and a second to take.
- **Menus**: tap a row, or drag or use the cross to move the cursor; OK,
  BACK, SORT and VIEW, and HELP at the top left. The game's menus do not read
  the shoulders, which stay faded there.
- **Battle**: tap a command; OK (a timed hit too), BACK, INFO (about the
  enemy), MORE (holds the second page open, for Charge and Escape) and COMBO
  at the top left; AUTO at the top right all battle. BACK, INFO, MORE and
  COMBO fade while a round plays.
- **Minigames** show the PS1 pad, as their prompts name its buttons.

Setting > Screen has the buttons' opacity, an FPS counter (top right) and
"Classic pad", which brings the PS1 pad back everywhere.

The picture fills the phone's screen by showing more of the scene to each
side (`[window] widescreen`, on by default there), the backdrop of the camp
menu and the memory card screens included. Title screens and movies keep
the PS1's shape, their sides filled out from the picture. A bof4.ini already
on the phone keeps its own setting: switch it in the camp menu under Setting
> Extras > Look. The wider picture costs speed, as the phone draws it on its
CPU; smooth motion rests while the phone falls behind, so the sound stays
whole. Disc loads and black screens are run ahead only while nothing is
playing: a stretch with sound in it keeps real time, so the music is not
dropped and does not return seconds on (Setting > Extras > Pace > Keep sound
turns that off, to run ahead through music too; Skip black off plays black
screens in real time).

Needs the Android SDK with an NDK (`ANDROID_HOME`, or
`~/Library/Android/sdk`; `ODIN_ANDROID_NDK` picks a specific one), cmake,
and a gradle. Odin's Android target only links shared objects
(`-target:linux_arm64 -subtarget:android -build-mode:shared`), which is why
the port is a `.so` a `NativeActivity` loads rather than an executable.

The APK is arm64 only: the recompiler's ARM64 backend and the SDL2 build
both target `arm64-v8a`.

Mods go in `port/mods/`, one directory each with a `mod.tsv` and a
`mod.elf` (`BOF4_MODS` names another directory, or `""` for none). They
are ps-recomp mods: hooks on the game's functions, in Odin or C, built
against this game's mod API, which setup writes to `mods/api/`.
`sh mods/build.sh` builds the mods in `mods/` (needs clang, ld.lld and
llvm-nm, and odin and llc for Odin); copy a built mod's directory into
`port/mods/` to use it. `mods/encounter_rate` is one, in Odin: the random
encounter rate, a setting. A mod's settings are set in
`port/mods/settings.tsv`, a line each of the mod's id, the setting's name
and its value, tab separated (`encounter_rate`, `rate`, `1024`); they take
effect at the next start. See ps-recomp's
[docs/porting.md](ps-recomp/docs/porting.md#mods) for the format. The
port runs mod code interpreted. A replay recorded without mods will not
play with mods loaded.

## Layout

| Path | What |
|---|---|
| `port/src/qol` | features and mods, hooked into game functions |
| `port/src/rec` | generated: the recompiled game code (not in the repo) |
| `android/` | the Android app: Gradle project, activity, manifest |
| `tools/` | `bof4tools` (in Odin): setup, disc and overlay extractors, map block tool, research helpers; Ghidra scripts |
| `docs/` | reverse-engineering and modding notes: start at [docs/README.md](docs/README.md) |
| `mods/` | mods built against the game's mod API (`mods/build.sh`) |
| `tests/` | `run.py`: replays recorded sessions and routes headless and compares every present against a recorded reference, see [tests/README.md](tests/README.md) |

## Modding

[docs/architecture.md](docs/architecture.md) explains how the port runs the
game and how to hook a game function. The other guides record what is known
about the game's field engine, maps and story flags, battle, text, and
graphics, with addresses.

## License

GPL-3.0; see [LICENSE](LICENSE). Breath of Fire IV is © Capcom. This project
is not affiliated with or endorsed by Capcom.
