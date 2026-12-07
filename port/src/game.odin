// Breathing the game: the run itself, shared by the desktop entry point
// (main.odin) and the Android one (main_android_linux.odin).
//
// Only the disc's location differs between them: the desktop takes it from
// the command line, Android from the app's own files directory, where the
// Gradle project unpacks it from the APK's assets on first run.
package main

import "core:fmt"
import "core:os"

import "ps:core"
import "ps:core/disc"
import psx "ps:psx"
import "qol"
import "rec"

// The game's executable, read out of the extracted disc tree.
game_exe :: proc(disc_dir: string) -> []u8 {
	exe_path := fmt.tprintf("%s/SLUS_013.24", disc_dir)
	exe, err := os.read_entire_file(exe_path, context.allocator)
	if err != nil {
		fmt.eprintln("cannot read", exe_path)
		return nil
	}
	return exe
}

// Run the game with its disc at `disc_dir`, cue sheet `cue`. Returns whether
// the machine ran; the caller exits.
game_run :: proc(disc_dir, cue: string) -> bool {
	exe := game_exe(disc_dir)
	if exe == nil {
		return false
	}
	// Mods (ps-recomp docs/porting.md "Mods"): every subdirectory of `mods/`
	// beside bof4.ini with a mod.tsv, or of BOF4_MODS when set ("" none).
	// The port does not compile them, so they run interpreted. The disc's
	// id is what a mod's `disc` field is checked against.
	mods, mods_set := core.env_lookup("MODS")
	if !mods_set {
		mods = "mods"
	}
	disc_id := ""
	if d, opened := disc.open(cue); opened {
		disc_id, _ = disc.id(&d)
		disc.close(&d)
	}
	return psx.run(
		{
			exe = exe,
			disc = cue,
			title = "Breath of Fire IV",
			funcs = rec.EXE_FUNCS[:],
			overlays = rec.register_overlays,
			// Machine code built from the same recompile (its native_arch and
			// native_out options) in place of the Odin functions; on failure
			// the Odin ones stay.
			native = core.env("NATIVE_FILE"),
			cards = {"bof4_slot1.mcd", "bof4_slot2.mcd"},
			setup = qol.boot,
			hooks = qol.init,
			quit = qol.session_quit,
			mods = mods,
			disc_id = disc_id,
		},
	)
}
