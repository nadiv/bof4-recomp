#+build linux:android
package qol

import "core:time"

import sdl "vendor:sdl2"

// The command MainActivity.onUnhandledMessage restarts the app on: SDL leaves
// those from 0x8000 to the app.
@(private = "file")
COMMAND_RESTART :: 0x8001

// How long to wait for the helper to end this process before giving up and
// letting the host exit, which closes the app.
@(private = "file")
RESTART_WAIT :: 5 * time.Second

// Close the app: the activity finishes, SDL sends the quit and the host shuts
// down. SDL calls the system's own Back for this, past MainActivity's
// question.
@(private)
android_finish :: proc() {
	sdl.AndroidBackButton()
}

// Ask the activity to start the app over. Its helper, an activity in a
// process of its own, ends this one and launches the app anew; this waits for
// that.
@(private)
android_restart :: proc() {
	sdl.AndroidSendMessage(COMMAND_RESTART, 0)
	time.sleep(RESTART_WAIT)
}
