// Breath of Fire IV on Android.
//
// SDL's Android video driver needs its own Java host (SDLActivity): it sets
// up the JNI environment, the activity and the surface, and then calls this
// library's `SDL_main` with the arguments Java passes. So the entry point
// here is `SDL_main`, not `main`, and there is no window to create and no
// event loop of our own.
//
// The game is unchanged: `game_run` builds the same machine the desktop entry
// point does, and `psx` runs the recompiled game on it.
//
// The disc is not an argument. It lives in the app's external files
// directory, which SDL reports as the external storage path; the port finds
// "disc" and its cue sheet by relative name, exactly as on the desktop.
#+build linux:android
package main

import "core:c"
import "core:fmt"
import "core:os"
import "core:strings"
import "base:runtime"

import "core:sys/android"
import sdl "vendor:sdl2"

import "ps:core"

DISC_SUB :: "disc"
CUE :: "Breath of Fire IV.cue"
// An app has no shell to set the port's settings (BOF4_TRACE and the rest)
// from, so they may be written in this file in the files directory, one
// NAME=value a line; a line starting with '#' is a comment.
ENV_FILE :: "env.txt"

// Android has no console: stderr goes nowhere unless the runtime is told to
// send it to logcat, and this build does not use Odin's native app glue (SDL
// hosts the process instead), so the port logs through liblog itself.
log_line :: proc(text: string) {
	android.__android_log_write(.INFO, "bof4", cstring(raw_data(text)))
}
// SDL calls this from its Java host via dlsym, as a C function.
//
// It is `proc "c"` on purpose: Odin's default convention passes a hidden
// `context` argument that a C caller does not supply, so reading it faults
// on the first statement. A `proc "c"` has no context, so the work goes to
// `android_start`, which is a "contextless" procedure: a `proc "c"` has no
// context to pass on, and a contextless one sets it itself.
//
// @(export) keeps the name unmangled. The arguments are raw pointers, not
// slices: Odin passes a slice as two words (pointer and length), and SDL
// would hand it the argc value as the length.
@(export)
SDL_main :: proc "c" (argc: c.int, argv: ^cstring) -> c.int {
	ok := android_start()
	return ok ? 0 : 1
}

// MainActivity.nativeBack: Android's Back, then the player's answer to its
// question (core.Back), for the host's event loop. Java's thread.
@(export, link_name = "Java_dev_bankor_bof4_MainActivity_nativeBack")
native_back :: proc "c" (env, class: rawptr, code: i32) {
	context = runtime.default_context()
	core.back_push(core.Back(code))
}

// The game, on SDL's thread.
//
// Odin's context is thread-local, and it is empty on the thread SDL creates
// for the game: SDL's Java host made that thread, so Odin's runtime never
// set it up. It is set here, before anything allocates.
android_start :: proc "contextless" () -> bool {
	context = runtime.default_context()
	log_line("SDL_main entered")

	// SDL's Java host sets up the JNI environment and activity before this.
	root := sdl.AndroidGetExternalStoragePath()
	log_line(fmt.tprintf("storage path: %v", root))
	if root == nil {
		log_line("no external storage: the disc cannot be found")
		return false
	}
	dir := string(root)
	if err := os.chdir(dir); err != nil {
		log_line(fmt.tprintf("cannot enter %v: %v", dir, err))
		return false
	}
	env_file_load()
	// From here Android's Back asks before it ends the game.
	core.back_ready()
	log_line("running the game")
	if !game_run(DISC_SUB, CUE) {
		log_line(fmt.tprintf("the game did not start: is the disc copied into %v?", dir))
		return false
	}
	return true
}

// Set the environment ENV_FILE holds, if there is one.
env_file_load :: proc() {
	data, err := os.read_entire_file(ENV_FILE, context.temp_allocator)
	if err != nil {
		return
	}
	text := string(data)
	for line in strings.split_lines_iterator(&text) {
		entry := strings.trim_space(line)
		if entry == "" || entry[0] == '#' {
			continue
		}
		name, sep, value := strings.partition(entry, "=")
		if sep == "" || os.set_env(strings.trim_space(name), strings.trim_space(value)) != nil {
			log_line(fmt.tprintf("%v: bad line %v", ENV_FILE, entry))
			continue
		}
		log_line(fmt.tprintf("%v: %v", ENV_FILE, entry))
	}
}
