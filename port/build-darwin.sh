#!/bin/sh
# Build the port on macOS (arm64 and amd64).
#
# The same build as build.sh, with one difference: no -microarch by default, so
# the binary targets this Mac's CPU family rather than one exact
# microarchitecture.
#
# SDL2 must be installed (brew install sdl2): the port links it and also
# dlopens it by name at run time to reach SDL_RenderSetVSync.
#
# A first argument `debug` adds debug info (-debug). Set BOF4_OPT=none for an
# unoptimized build; other flags pass through, e.g. ./build-darwin.sh
# -sanitize:address. BOF4_ARCH picks the CPU target, e.g. apple-m1 or
# apple-m4 (arm64), or x86-64-v3. Default: Odin's own choice for this host.
#
# PS_RECOMP names the ps-recomp checkout; the default is the repository
# root's ps-recomp/.
set -e
cd "$(dirname "$0")"

debug=
if [ "${1:-}" = debug ]; then
	debug=-debug
	shift
fi

arch=
if [ -n "${BOF4_ARCH:-}" ]; then
	arch="-microarch:$BOF4_ARCH"
fi

# SDL2 comes from Homebrew: `sdl2` on its own, or `sdl2-compat` (which is SDL3
# in front of SDL2 and installs the same libSDL2-2.0.0.dylib). Take whichever
# the machine has, and SDL2_DIR or SDL2_DYLIB to point at one by hand.
sdl_dylib="${SDL2_DYLIB:-}"
if [ -z "$sdl_dylib" ]; then
	for prefix in "${SDL2_DIR:-}" /opt/homebrew/opt/sdl2 /opt/homebrew/opt/sdl2-compat \
		/usr/local/opt/sdl2 /usr/local/opt/sdl2-compat; do
		[ -n "$prefix" ] || continue
		for candidate in "$prefix/lib/libSDL2-2.0.0.dylib" "$prefix/libSDL2-2.0.0.dylib"; do
			if [ -f "$candidate" ]; then
				sdl_dylib=$candidate
				break 2
			fi
		done
	done
fi
if [ -z "$sdl_dylib" ]; then
	echo "build-darwin.sh: no libSDL2-2.0.0.dylib found (brew install sdl2, or set SDL2_DIR)" >&2
	exit 1
fi

# The port dlopens libSDL2 by name at run time to reach SDL_RenderSetVSync.
# The binary already links Homebrew's SDL2, so the dlopen resolves to that
# same loaded image; copying it next to the binary would register a second
# copy of its Objective-C classes, which SDL warns about (and which can crash).
odin build src -out:bof4 -use-separate-modules $debug -o:"${BOF4_OPT:-speed}" $arch -collection:ps="${PS_RECOMP:-../ps-recomp}" -define:ENV_PREFIX=BOF4_ "$@"
