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
package dev.bankor.bof4;

import org.libsdl.app.SDLActivity;

import android.os.Bundle;
import android.view.WindowManager;
import android.widget.Toast;

import java.io.File;

public class MainActivity extends SDLActivity {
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
