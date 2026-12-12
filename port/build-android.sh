#!/bin/sh
# Build the Android app: the port's native library, SDL2 for Android, and the
# APK that packages them.
#
#   sh port/build-android.sh          # the APK
#   sh port/build-android.sh native   # just the native library
#
# The port is arm64 only: the recompiler's ARM64 backend targets it, and the
# SDL2 build is made for arm64-v8a.
#
# Needs: the Android SDK (ANDROID_HOME, or ~/Library/Android/sdk), the NDK in
# it, and cmake. Odin's Android target is -target:linux_arm64
# -subtarget:android, and it only links shared objects, so the port is a .so
# loaded by a NativeActivity rather than an executable.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
android="$root/android"

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
ndk=${ODIN_ANDROID_NDK:-$(ls -d "$sdk"/ndk/* 2>/dev/null | sort -V | tail -1)}
if [ -z "$ndk" ] || [ ! -d "$ndk" ]; then
	echo "no NDK in $sdk/ndk; install one with the SDK manager" >&2
	exit 1
fi
export ODIN_ANDROID_NDK="$ndk"

cmake_bin=${CMAKE:-$sdk/cmake/3.22.1/bin/cmake}
if [ ! -x "$cmake_bin" ]; then
	cmake_bin=$(command -v cmake || true)
fi
if [ -z "$cmake_bin" ]; then
	echo "cmake not found; install it or set CMAKE" >&2
	exit 1
fi

# SDL2, built for Android. The sources are fetched once into the tree's
# third_party/ (not tracked); the build lands in build-android/.
sdl_src="$root/third_party/SDL2-2.30.9"
sdl_build="$sdl_src/build-android-arm64"
if [ ! -d "$sdl_src" ]; then
	mkdir -p "$root/third_party"
	curl -sL "https://github.com/libsdl-org/SDL/releases/download/release-2.30.9/SDL2-2.30.9.tar.gz" \
		-o "$root/third_party/sdl2.tar.gz"
	tar xzf "$root/third_party/sdl2.tar.gz" -C "$root/third_party"
	rm -f "$root/third_party/sdl2.tar.gz"
fi
if [ ! -f "$sdl_build/libSDL2.so" ]; then
	echo "== building SDL2 for android-arm64"
	"$cmake_bin" -S "$sdl_src" -B "$sdl_build" \
		-DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
		-DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-29 \
		-DCMAKE_BUILD_TYPE=Release \
		-DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_TEST=OFF \
		>"$sdl_build.log" 2>&1 || { cat "$sdl_build.log" >&2; exit 1; }
	"$cmake_bin" --build "$sdl_build" -j"$(sysctl -n hw.ncpu)" \
		>>"$sdl_build.log" 2>&1 || { cat "$sdl_build.log" >&2; exit 1; }
fi

# SDL's Java host (SDLActivity) is what sets up the JNI environment, the
# activity and the surface before the game's library is loaded; SDL's Android
# video driver cannot start without it. It is copied into the app rather than
# vendored, so the repository holds no third-party source of its own.
mkdir -p "$android/app/src/main/java/org/libsdl/app"
cp "$sdl_src/android-project/app/src/main/java/org/libsdl/app/"*.java \
	"$android/app/src/main/java/org/libsdl/app/"

# The port itself, as a shared object. -no-entry-point because on Android
# there is no `main`: SDL's Java host loads this library and calls SDL_main.
#
# -o:speed matters more here than anywhere else: Odin's default build has
# almost no optimization, and a recompiled game that runs the clip, the SPU
# mixer and the software rasterizer on a phone's cores is unusable without
# it (135% CPU at detail 1 against 12% optimized).
#
# -use-separate-modules, as the desktop builds have it: optimized as one unit
# the recompiled game takes more memory than a 16 GB Mac can page out, and
# the compiler is killed.
lib="$android/app/src/main/jniLibs/arm64-v8a"
mkdir -p "$lib"
echo "== building the port for android-arm64"
odin build "$here/src" -out:"$lib/libbof4.so" -build-mode:shared \
	-target:linux_arm64 -subtarget:android -no-entry-point \
	-use-separate-modules -o:"${BOF4_OPT:-speed}" \
	-collection:ps="${PS_RECOMP:-$root/ps-recomp}" \
	-define:ENV_PREFIX=BOF4_ \
	-extra-linker-flags:"-L$sdl_build -Wl,-Bsymbolic-functions"

cp "$sdl_build/libSDL2.so" "$lib/libSDL2.so"
echo "== native library:"
ls -la "$lib"

if [ "${1:-}" = "native" ]; then
	exit 0
fi

# The launcher icon, drawn from the player's disc (the repository holds none of
# the game's art). Without the disc, or with one that is not the US release's,
# the app gets the plain icon in android/app/src/fallback.
icon="$android/app/src/icon"
rm -rf "$icon"
if [ -d "$root/disc/BIN/SYSTEM" ]; then
	tools="$root/tools"
	if [ ! -x "$tools/bof4tools" ] || [ "$tools/app_icon.odin" -nt "$tools/bof4tools" ]; then
		echo "== building bof4tools"
		sh "$tools/build.sh"
	fi
	echo "== drawing the app icon from the disc"
	"$tools/bof4tools" app-icon "$root/disc" "$icon/res" || {
		rm -rf "$icon"
		echo "no icon from the disc; the app gets the plain one" >&2
	}
else
	echo "no disc/ in $root; the app gets the plain icon"
fi

# The APK. The Android plugin (android/app/build.gradle.kts, version 8.7.3)
# refuses a gradle older than this, and only after the native library is built.
min_gradle=8.9

# gradle_version <gradle>: its version, read from its folder (gradle-X.Y.Z/bin)
# when it has one, as the wrapper cache's do, otherwise asked of it.
gradle_version() {
	dir=$(basename "$(dirname "$(dirname "$1")")")
	case "$dir" in
	gradle-[0-9]*) echo "${dir#gradle-}" ;;
	*) "$1" --version 2>/dev/null | sed -n 's/^Gradle //p' | head -1 ;;
	esac
}

# at_least <version> <other>: whether version is other or newer.
at_least() {
	[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$2" ]
}

# The newest gradle of the wrapper cache, the Android Studio's or the one on
# PATH that is new enough: the cache lists the oldest first, and keeps every
# version the machine has ever used.
gradle="" best="" seen=""
for c in "$HOME/.gradle/wrapper/dists"/gradle-*/*/gradle-*/bin/gradle \
	/app/*/Contents/*/gradle/bin/gradle \
	"$(command -v gradle || true)"; do
	[ -x "$c" ] || continue
	v=$(gradle_version "$c")
	[ -n "$v" ] || continue
	seen="$seen $v"
	at_least "$v" "$min_gradle" || continue
	if [ -z "$best" ] || ! at_least "$best" "$v"; then
		gradle="$c" best="$v"
	fi
done
if [ -z "$gradle" ]; then
	echo "no gradle $min_gradle or newer found (the Android plugin needs it);${seen:+ found only$seen;} install one or run this with 'native'" >&2
	exit 1
fi

echo "== building the APK with gradle $best"
cd "$android"
# Gradle's incremental assembly appends a changed jniLib instead of rewriting
# it, leaving the previous copy as a hole of zeros: a 40 MB APK became 79 MB.
# Removing the output first makes every build the size it should be.
rm -rf app/build/outputs/apk
"$gradle" --no-daemon assembleDebug
echo
echo "APK: $android/app/build/outputs/apk/debug/app-debug.apk"
