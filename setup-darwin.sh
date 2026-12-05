#!/bin/sh
# Prepare a checkout on macOS from your own copy of the disc, then build the
# port. The same steps as setup.sh, with build-darwin.sh.
#
# Needs "Breath of Fire IV.cue" and its two .bin tracks (US release,
# SLUS-01324) in this folder, Odin dev-2026-12 or newer on PATH, and SDL2 from
# Homebrew (brew install sdl2). Arguments pass through to build-darwin.sh.
set -e
cd "$(dirname "$0")"
sh tools/build.sh
tools/bof4tools setup
sh port/build-darwin.sh "$@"
echo "built port/bof4: run it from port/ (cd port && ./bof4)"
