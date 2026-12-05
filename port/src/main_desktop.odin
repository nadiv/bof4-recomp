// Breath of Fire IV (SLUS-01324), statically recompiled from MIPS to Odin.
//
// The executable's code runs as recompiled procedures (package rec) on top of
// an emulated PS1 (package psx): RAM, BIOS HLE, GPU, CD-ROM, pad, timers.
//
// The game itself is one run (game.odin). This file is the desktop entry
// point: the disc comes from the command line. On Android there is no `main`
// at all (the build passes -no-entry-point): SDL's Java host loads the
// library and calls SDL_main in main_android_linux.odin, with the disc in the
// app's own external files directory.
package main

import "core:fmt"
import "core:os"

main :: proc() {
	disc_dir := len(os.args) > 1 ? os.args[1] : "../disc"
	cue := len(os.args) > 2 ? os.args[2] : "../Breath of Fire IV.cue"

	if !game_run(disc_dir, cue) {
		os.exit(1)
	}
	fmt.eprintln("game returned from its entry point")
}
