#!/bin/sh
# Build a self-contained macOS application bundle: build/Breath of Fire IV.app
#
# One package, nothing to copy beside it: the port binary, SDL, the Vulkan
# loader and MoltenVK all live inside the .app, along with the disc data the
# game streams at run time (disc/, and the cue sheet the port opens at start).
# Drag it to Applications and double-click one icon.
#
# The game's code is already native: setup recompiled it. What the bundle adds
# is the data, which no port may redistribute, so it is made from your own disc
# on your own machine. Do not share the bundle.
#
# Needs the port built first (port/build-darwin.sh) and the disc extracted
# (tools/bof4tools setup, which setup-darwin.sh runs).
#
#   sh tools/bundle-darwin.sh [out dir]
#
# BOF4_APP_NAME names the app; BOF4_BUNDLE_ID its bundle identifier.
set -e
cd "$(dirname "$0")/.."

app_name="${BOF4_APP_NAME:-Breath of Fire IV}"
bundle_id="${BOF4_BUNDLE_ID:-dev.nadiv.bof4}"
out="${1:-build}"

exe=port/bof4
disc=disc
cue="Breath of Fire IV.cue"

for f in "$exe" "$disc/SLUS_013.24" "$cue"; do
	if [ ! -e "$f" ]; then
		echo "bundle-darwin.sh: missing $f" >&2
		echo "  build the port (sh port/build-darwin.sh) and extract the disc (tools/bof4tools setup)" >&2
		exit 1
	fi
done

# The cue sheet names its tracks by file name, so the tracks it references
# have to sit beside it inside the bundle. Every FILE line must resolve. A
# name may hold spaces, so the quoted field after FILE is matched as one and
# read a line at a time: a shell loop over words would split it.
tracks=$(sed -n 's/^[[:space:]]*FILE[[:space:]]*"\([^"]*\)".*/\1/p' "$cue")
printf '%s\n' "$tracks" | while IFS= read -r t; do
	[ -z "$t" ] && continue
	if [ ! -e "$t" ]; then
		echo "bundle-darwin.sh: the cue names \"$t\", which is not here" >&2
		exit 1
	fi
done

app="$out/$app_name.app"
contents="$app/Contents"
frameworks="$contents/Frameworks"
rm -rf "$app"
mkdir -p "$contents/MacOS" "$contents/Resources/data" "$frameworks"

cp "$exe" "$contents/MacOS/bof4"
cp "$cue" "$contents/Resources/data/"
printf '%s\n' "$tracks" | while IFS= read -r t; do
	[ -z "$t" ] && continue
	cp "$t" "$contents/Resources/data/"
done
cp -R "$disc" "$contents/Resources/data/disc"

# The app's icon, when the checkout has one (assets/bof4.icns, made from
# assets/bof4-icon.png with iconutil).
if [ -f assets/bof4.icns ]; then
	cp assets/bof4.icns "$contents/Resources/AppIcon.icns"
fi

# The settings a first run starts from. Written into the bundle; the launcher
# copies it into Application Support the first time, and the game's own
# options screen edits it there.
if [ -f assets/bof4.ini ]; then
	cp assets/bof4.ini "$contents/Resources/data/bof4.ini"
fi

# --- the libraries the binary needs, inside the bundle -----------------------
# The binary links SDL and opens the Vulkan loader by path, so both have to
# travel with it: Homebrew's /opt/homebrew tree is not on a player's machine.
# SDL is linked by install name, so its own path is rewritten to @rpath and
# the bundle is added to the rpaths. The loader is found through
# @executable_path (see core/vulkan_darwin.odin), so it needs no rewrite.
find_lib() { # find_lib <out name> <brew formula dirs...>
	name=$1
	shift
	for dir in "$@"; do
		for candidate in "$dir/lib/$name" "$dir/$name" "$dir"; do
			if [ -f "$candidate" ]; then
				printf '%s\n' "$candidate"
				return 0
			fi
		done
	done
	return 1
}

sdl=$(find_lib libSDL2-2.0.0.dylib \
	"${SDL2_DIR:-}" /opt/homebrew/opt/sdl2 /opt/homebrew/opt/sdl2-compat \
	/usr/local/opt/sdl2 /usr/local/opt/sdl2-compat) || {
	echo "bundle-darwin.sh: no libSDL2-2.0.0.dylib (brew install sdl2, or set SDL2_DIR)" >&2
	exit 1
}
cp "$sdl" "$frameworks/"

# The Vulkan loader, and the ICD it finds. MoltenVK reads its manifest by
# absolute path, so the bundled manifest has to name the bundled copy.
loader=/opt/homebrew/lib/libvulkan.1.dylib
moltenvk=/opt/homebrew/lib/libMoltenVK.dylib
vulkan=1
# readlink -f is not on every macOS, so resolve with cd/pwd -P.
real_path() { (cd "$(dirname "$1")" && printf '%s/%s\n' "$(pwd -P)" "$(basename "$1")"); }
if [ -f "$loader" ] && [ -f "$moltenvk" ]; then
	cp "$(real_path "$loader")" "$frameworks/libvulkan.1.dylib"
	cp "$(real_path "$moltenvk")" "$frameworks/libMoltenVK.dylib"
	# The manifest goes under Resources, not beside the loader: a Vulkan
	# "icd.d" directory inside Contents/Frameworks reads as a subcomponent
	# bundle to codesign, which then refuses to sign the app at all. The
	# launcher names it in VK_ICD_FILENAMES instead (see below). Its
	# library_path is relative to the manifest, so the bundle can be moved.
	mkdir -p "$contents/Resources/vulkan/icd.d"
	cat > "$contents/Resources/vulkan/icd.d/MoltenVK_icd.json" <<'ICD'
{
	"file_format_version": "1.0.0",
	"ICD": {
		"library_path": "../../../Frameworks/libMoltenVK.dylib",
		"api_version": "1.4.0",
		"is_portability_driver": true
	}
}
ICD
	echo "  vulkan: loader + MoltenVK inside the bundle"
else
	vulkan=0
	echo "bundle-darwin.sh: no Vulkan loader at $loader; the app draws in software" >&2
	echo "  (brew install molten-vk vulkan-loader)" >&2
fi

# SDL's install name points at Homebrew; rewrite it to the bundle's rpath. The
# current name is read from the binary rather than assumed, so either Homebrew
# formula (sdl2, sdl2-compat) works.
sdl_name=$(otool -L "$contents/MacOS/bof4" | awk '/libSDL2/{print $1; exit}')
if [ -n "$sdl_name" ]; then
	install_name_tool -change "$sdl_name" @rpath/libSDL2-2.0.0.dylib "$contents/MacOS/bof4"
fi
install_name_tool -add_rpath @executable_path/../Frameworks "$contents/MacOS/bof4" 2>/dev/null || true

# The port streams the disc's files from the extracted directory and needs the
# cue to identify the disc, so the launcher hands both by absolute path: the
# working directory of a double-clicked app is not the bundle.
#
# It also cd's into the app's data folder. The port reads its settings, mods
# and memory cards from the working directory, and a double-clicked app starts
# in "/", where those writes fail; the data folder is inside the bundle, so
# saves live beside the game and move with it.
cat > "$contents/MacOS/launch" <<'LAUNCH'
#!/bin/sh
# Start the port with the bundle's own data, wherever the bundle is installed.
here=$(cd "$(dirname "$0")" && pwd)
data="$here/../Resources/data"
frameworks="$here/../Frameworks"
# Saves and settings live in ~/Library/Application Support, not inside the
# bundle: a .app moved to /Applications is often read-only, its signature
# breaks if anything inside it changes, and a save should survive the app
# being replaced by a newer build. The port reads and writes these files in
# its working directory, so that is where it runs.
support="$HOME/Library/Application Support/Breath of Fire IV"
mkdir -p "$support" 2>/dev/null
cd "$support" 2>/dev/null || cd "$data" || exit 1
# The disc data stays in the bundle and is handed over by absolute path.
# A first run copies the settings the bundle ships, if it ships any.
if [ ! -f bof4.ini ] && [ -f "$data/bof4.ini" ]; then
	cp "$data/bof4.ini" bof4.ini 2>/dev/null
fi
# A bundled copy of the ICD manifest, so the loader finds MoltenVK inside the
# bundle even on a machine with no Vulkan installed.
icd="$here/../Resources/vulkan/icd.d/MoltenVK_icd.json"
if [ -f "$icd" ]; then
	VK_ICD_FILENAMES="$icd"
	export VK_ICD_FILENAMES
fi
# A double-click has no terminal to print to, so keep the port's own messages:
# they name a missing file or a bad setting when something goes wrong.
log="$HOME/Library/Logs/bof4.log"
mkdir -p "$(dirname "$log")" 2>/dev/null
if [ -w "$(dirname "$log")" ]; then
	exec "$here/bof4" "$data/disc" "$data/Breath of Fire IV.cue" >"$log" 2>&1
fi
exec "$here/bof4" "$data/disc" "$data/Breath of Fire IV.cue"
LAUNCH
chmod +x "$contents/MacOS/launch" "$contents/MacOS/bof4"

# The mods the port reads from the working directory, when the checkout built
# them (mods/<name>/mod.elf). Absent, the port starts without them.
if [ -d mods ]; then
	for m in mods/*/; do
		[ -f "$m/mod.elf" ] || continue
		name=$(basename "$m")
		mkdir -p "$contents/Resources/data/mods/$name"
		cp "$m/mod.elf" "$contents/Resources/data/mods/$name/"
		[ -f "$m/mod.tsv" ] && cp "$m/mod.tsv" "$contents/Resources/data/mods/$name/"
	done
fi

cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>$app_name</string>
	<key>CFBundleDisplayName</key>
	<string>$app_name</string>
	<key>CFBundleIdentifier</key>
	<string>$bundle_id</string>
	<key>CFBundleExecutable</key>
	<string>launch</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleShortVersionString</key>
	<string>0.3.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>11.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST

# Apple silicon refuses an unsigned binary, and the rewritten install names
# invalidate any earlier signature, so sign last, after the payload is in
# place. The nested libraries are signed first, by name: --deep is discouraged
# and here it fails outright, taking the manifest directory under Frameworks
# for a subcomponent bundle and refusing the whole app.
for lib in "$frameworks"/*.dylib; do
	[ -f "$lib" ] || continue
	codesign --force --sign - "$lib" 2>/dev/null || true
done
codesign --force --sign - "$app" 2>/dev/null || \
	echo "bundle-darwin.sh: codesign failed; the app may not launch on Apple silicon" >&2

echo "built $app"
echo "  double-click it, or: open \"$app\""
