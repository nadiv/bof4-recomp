# AGENTS.md

Working notes for agents and humans on this fork. Our fork is
`nadiv/bof4-recomp`; the upstream is `plaught-armor/bof4-recomp`. The
`ps-recomp` submodule is forked at `nadiv/ps-recomp`.

## What this repository is

A native port of Breath of Fire IV (PS1, US release SLUS-01324), made by
statically recompiling the game's MIPS code to Odin. It contains no game code
or data: the disc image is needed to build it, and stays local.

## Toolchain, pinned

- **Odin `dev-2026-10`.** Not a newer release. `dev-2026-12` removes
  `compress.Context_Memory_Input`, which `recomp` and `ps2` use, and the build
  fails. Homebrew's `odin` is currently a newer release and does not build this
  port; install the pinned release from
  <https://github.com/odin-lang/Odin/releases/tag/dev-2026-10> and put it first
  on `PATH`.
- **SDL2** (`brew install sdl2` on macOS, the system package on Linux).
- About 10 GB of RAM to build the port.

## Commands

Build and run the port (from the repository root, with the disc images and
`port/src/rec` already in place):

```sh
sh port/build.sh          # Linux
sh port/build-darwin.sh   # macOS
cd port && ./bof4
```

From scratch, with the disc image in the repository root as
`Breath of Fire IV.cue` and its two `.bin` tracks:

```sh
sh setup.sh              # Linux
sh setup-darwin.sh       # macOS
```

Type-check the way CI does. The runtime packages are libraries, so they need
`-no-entry-point`; without it Odin reports `Undefined entry point procedure
'main'` and checks nothing. Run from the repository root:

```sh
for p in ps-recomp/psx ps-recomp/core ps-recomp/core/disc ps-recomp/ps2 ps-recomp/psx/host; do
	odin check "$p" -no-entry-point -collection:ps=ps-recomp -target:darwin_arm64
done
odin check tools -collection:ps=ps-recomp -target:darwin_arm64
odin check ps-recomp/recomp -collection:ps=ps-recomp -target:darwin_arm64
odin check port/src -collection:ps=ps-recomp -target:darwin_arm64
```

Match failures with `ERROR|Error:`, case-insensitively. Odin prints some as
uppercase `ERROR:`; a case-sensitive `grep "Error"` silently passes a run that
never checked anything.

Run the port headless, to a fixed number of emulated frames:

```sh
cd port && BOF4_HEADLESS=1 BOF4_GPU=sw BOF4_FRAMES=600 ./bof4
```

Add `BOF4_TRACE=perf` to see pacing, vsync and audio meters (`ran dry`,
`dropped`, `drift`). Dump frames as PPM (`BOF4_DUMP`, `BOF4_DUMP_EVERY`):

```sh
cd port && BOF4_HEADLESS=1 BOF4_GPU=sw BOF4_DUMP=/tmp/dump BOF4_DUMP_EVERY=300 \
	BOF4_FRAMES=3000 ./bof4
```

## Rules for changes

- **One issue, one branch, one closing PR.** Open an issue on
  `nadiv/bof4-recomp`, branch from `main` named for the issue, and open a PR
  that closes it with `Closes #N`.
- **Our repos only.** `nadiv/bof4-recomp` and `nadiv/ps-recomp`. No pull
  requests to `plaught-armor/*`; an upstream PR needs the owner's explicit
  go-ahead.
- **At most 400 changed lines per commit.** Split larger work into several
  commits on the same branch.
- **Do not commit game data.** `disc/`, `overlays/`, `port/src/rec/`, the disc
  images and the builds stay local; `.gitignore` covers them. Keep the
  `ps-recomp` submodule pinned to a commit that exists in `nadiv/ps-recomp`.
- **Verify before claiming.** A build that compiles is not a port that runs.
  Run it headless for a few thousand frames, check the exit code and the audio
  meters, and say what was actually run.
- **Keep the upstream code style.** Tabs, `snake_case`, and comments that say
  why rather than what.

## What is known about macOS

- Builds and runs on macOS arm64 (verified: 3000 frames, exit 0, rendered
  output).
- **Vulkan is not set up.** No MoltenVK driver is installed, so the port draws
  in software (`BOF4_GPU=sw`). Expect a low frame rate and no hi-res.
- **No background room loading on macOS.** A `fork()` child inherits SDL's
  audio device and feeds the same hardware stream from two processes, which is
  audible as stuttering, and a child outliving its parent can strand a
  CoreAudio buffer that keeps looping (seen on HDMI output). Rooms load when
  the party enters them, as on Windows. Do not reintroduce the fork without
  fixing the audio handoff.
- `SDL_RenderSetVSync` is found through a NULL `dlopen` handle: a bare dylib
  name has no search path on macOS, so `dlopen("libSDL2-2.0.0.dylib")` returns
  nil and vsync silently falls back to sleep pacing.
- If audio sticks after a crash, reconnect the output device (HDMI), or
  `sudo killall coreaudiod`. A crashed process can leave CoreAudio looping a
  buffer with no client attached.
