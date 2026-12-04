// Breath of Fire IV on Android.
//
// The game is unchanged: `game_run` builds the same machine the desktop entry
// point does, and `psx` runs the recompiled game on it. What differs is where
// the disc comes from and how the process is hosted.
//
// The disc is not an argument here. It lives in the activity's external files
// directory, handed over as `ANativeActivity.externalDataPath`; the port
// changes into it and finds "disc" and its cue sheet by relative name,
// exactly as it does on the desktop.
//
// SDL's Android video driver takes the surface from the activity the process
// was started for, so there is no window to create: the glue's APP_CMD_*
// callbacks only need to let the game pause with the activity.
#+build linux:android
package main

import "core:fmt"
import "core:os"

import "core:sys/android"
import glue "core:sys/android/native_app_glue"

// The disc's folder, in the activity's external files directory.
DISC_SUB :: "disc"
CUE :: "Breath of Fire IV.cue"

// Hosted by the activity: called from `main` when the target is Android.
android_run :: proc() {
	app := glue.app()

	app.onAppCmd = proc(app: ^glue.android_app, cmd: i32) {
		switch cmd {
		case glue.APP_CMD_INIT_WINDOW:
			// The surface is ready. SDL has it already; the game draws on.
		case glue.APP_CMD_TERM_WINDOW:
			// The surface is going away. The game keeps running and draws
			// again on the next INIT_WINDOW.
		case:
			// The rest (focus, resize, low memory) need nothing yet.
		}
	}

	// Where the player copies the disc: the same directory MainActivity
	// offers them. `app.activity` is the one this process runs under.
	root := ""
	if app.activity != nil {
		root = string(app.activity.externalDataPath)
	}
	if root == "" {
		fmt.eprintln("no activity: the disc cannot be found")
		return
	}
	if err := os.chdir(root); err != nil {
		fmt.eprintln("cannot enter", root, err)
		return
	}

	// `qol.boot` reads bof4.ini and picks the renderer; `game_run` installs
	// `qol.init` as the machine's hooks, so the port's features come up
	// exactly as they do on the desktop.
	if !game_run(DISC_SUB, CUE) {
		fmt.eprintln("the game did not start: is the disc copied into", root, DISC_SUB, "?")
		return
	}

	// Return once the activity is gone: it waits for main to finish.
	for app.destroyRequested == 0 {
		source: ^glue.android_poll_source
		if android.ALooper_pollOnce(-1, nil, nil, (^rawptr)(&source)) >= 0 && source != nil {
			source.process(app, source)
		}
	}
}
