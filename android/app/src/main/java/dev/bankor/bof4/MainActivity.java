// Breath of Fire IV's Android activity.
//
// SDL owns the process: its SDLActivity sets up the JNI environment, the
// activity and the surface, loads libSDL2.so and then libbof4.so, and calls
// libbof4.so's SDL_main. That is the only place SDL's Android video driver
// gets what it needs, so this class overrides just two things: which library
// holds the entry point, and where the player's disc lives.
//
// The disc is not in the APK. A 1.2 GB image would make the APK impossible to
// ship; instead the player copies the two .bin tracks, the .cue and the
// extracted tree into the app's external files directory.
//
// The game starts itself over (the Setting screen's Title row) by asking this
// activity to: see onUnhandledMessage. Android's Back asks before it ends
// the game: see onBackPressed.
package dev.bankor.bof4;

import org.libsdl.app.SDLActivity;
import org.libsdl.app.SDLControllerManager;

import android.app.AlertDialog;
import android.content.Intent;
import android.os.Bundle;
import android.os.Process;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.WindowManager;
import android.widget.Toast;

import java.io.File;

public class MainActivity extends SDLActivity {
	// The commands the game's library sends through SDL_AndroidSendMessage;
	// SDL leaves those from COMMAND_USER up to the app.
	private static final int COMMAND_RESTART = COMMAND_USER + 1;

	// The hint the game's library sets once Back can be asked about
	// (core.BACK_HINT), and the codes it then takes (core.Back).
	private static final String BACK_HINT = "PS_BACK_HOLDS";
	private static final int BACK_HOLD = 0;
	private static final int BACK_KEEP = 1;

	// Back's question while it is up, else null.
	private AlertDialog backDialog;

	// Hand Back, or the answer to its question, to the game's event loop
	// (native_back in port/src/main_android_linux.odin).
	private static native void nativeBack(int code);

	// SDL loads "libmain.so" by default. The port's library is libbof4.so.
	@Override
	protected String getMainSharedObject() {
		return getApplicationInfo().nativeLibraryDir + "/libbof4.so";
	}

	// SDL2 first, then the game: the game's library links against SDL2.
	@Override
	protected String[] getLibraries() {
		return new String[] {"SDL2", "bof4"};
	}

	// An app cannot start itself over: its process has to end first, and a
	// process that ends takes its own activities with it. So a helper activity
	// in a process of its own does it (RestartActivity), and this process
	// waits to be ended.
	@Override
	protected boolean onUnhandledMessage(int command, Object param) {
		if (command != COMMAND_RESTART) {
			return false;
		}
		Intent restart = new Intent(this, RestartActivity.class);
		restart.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
		restart.putExtra(RestartActivity.PID, Process.myPid());
		startActivity(restart);
		return true;
	}

	// SDL's surface takes the Back key as one of the game's, so the system
	// never sees it: catch it first. A gamepad's or a mouse's button that
	// arrives as Back stays SDL's.
	@Override
	public boolean dispatchKeyEvent(KeyEvent event) {
		if (event.getKeyCode() != KeyEvent.KEYCODE_BACK
				|| SDLControllerManager.isDeviceSDLJoystick(event.getDeviceId())
				|| event.isFromSource(InputDevice.SOURCE_MOUSE)
				|| !nativeGetHintBoolean(BACK_HINT, false)) {
			return super.dispatchKeyEvent(event);
		}
		if (event.getAction() == KeyEvent.ACTION_UP && !event.isCanceled()) {
			onBackPressed();
		}
		return true;
	}

	// Quitting loses the play since the last save, so Back asks first, with
	// the game and its sound held behind the question; Back again keeps
	// playing. The Setting screen's Quit row does not come through here.
	@Override
	public void onBackPressed() {
		if (!nativeGetHintBoolean(BACK_HINT, false)) {
			super.onBackPressed();
			return;
		}
		if (backDialog != null) {
			return;
		}
		nativeBack(BACK_HOLD);
		backDialog = new AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
			.setTitle("Quit the game?")
			.setMessage("Anything you haven't saved will be lost.")
			.setNegativeButton("Keep playing", (dialog, which) -> keepPlaying())
			.setPositiveButton("Quit", (dialog, which) -> finish())
			.setOnCancelListener(dialog -> keepPlaying())
			.show();
	}

	private void keepPlaying() {
		backDialog = null;
		nativeBack(BACK_KEEP);
	}

	// SDL picks the orientation from the window's width over height, but the
	// port's window is made headless (hidden, 2:1) before the surface exists,
	// so that read lands portrait. The game is a PS1 game: landscape, always.
	@Override
	public void setOrientationBis(int w, int h, boolean resizable, String hint) {
		setRequestedOrientation(android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
	}

	@Override
	protected void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);

		// The picture takes the whole screen, beside the camera notch too:
		// held sideways that is a short edge, otherwise left as a black band.
		WindowManager.LayoutParams window = getWindow().getAttributes();
		window.layoutInDisplayCutoutMode =
			WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
		getWindow().setAttributes(window);

		// SDL_AndroidGetExternalStoragePath(), which the native side uses, is
		// getExternalFilesDir(null). The extracted disc goes in "disc" there.
		File root = getExternalFilesDir(null);
		File dir = new File(root, "disc");
		if (!dir.isDirectory() && !dir.mkdirs()) {
			Toast.makeText(this, "cannot make " + dir, Toast.LENGTH_LONG).show();
			return;
		}
		if (!new File(dir, "SLUS_013.24").isFile()) {
			Toast.makeText(
				this,
				"Copy the disc into " + root.getAbsolutePath(),
				Toast.LENGTH_LONG
			).show();
		}
	}
}
