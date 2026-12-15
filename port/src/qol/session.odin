// Leaving the game from inside it: the Setting screen's Title and Quit rows
// (setting_menu.odin).
//
// Quit closes the program as the window's close button does (an Android
// phone's Back asks first: MainActivity). Title starts it over, as a
// console's reset does. The game runs on task stacks of its own and the port
// keeps state beside it, so putting the machine back in place within this
// process would leave the two out of step, where a new run cannot.
//
// Either way the host shuts down first as on any quit (the audio closed, the
// window gone), then session_quit, its quit hook, starts the new run: a
// desktop's program replaces itself (session_posix.odin; on Windows a new
// process, session_windows.odin), and on Android the app's helper process
// relaunches it (session_android_linux.odin), as an app cannot start itself
// over.
package qol

import sdl "vendor:sdl2"

@(private)
Session_Exit :: enum u8 {
	None,
	Title, // run again from the start
	Quit,
}

@(private = "file")
session: struct {
	exit: Session_Exit,
}

// Leave the game: the host sees the same quit event as when its window is
// closed, and shuts down at its next vblank.
@(private)
session_leave :: proc(to: Session_Exit) {
	session.exit = to
	when ODIN_PLATFORM_SUBTARGET == .Android {
		if to == .Quit {
			// The activity finishes as for the Back key, and SDL quits the host.
			android_finish()
			return
		}
	}
	event := sdl.Event {
		type = .QUIT,
	}
	sdl.PushEvent(&event)
}

// The host's quit hook (psx.Boot.quit): it has shut down and is about to
// exit.
session_quit :: proc() {
	if session.exit != .Title {
		return
	}
	when ODIN_PLATFORM_SUBTARGET == .Android {
		android_restart()
	} else {
		restart_process()
	}
}
