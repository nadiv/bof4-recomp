// Breath of Fire IV's Android activity.
//
// NativeActivity hosts the port: the shared library built by
// `port/build-android.sh` is the activity's implementation, SDL2's Android
// driver supplies the window, input and audio, and the game itself is
// unchanged.
//
// The disc is not in the APK. A 1.2 GB image would make the APK impossible to
// ship; instead the player copies the two .bin tracks and the .cue into the
// app's external files directory. The native side takes that path from the
// activity itself (ANativeActivity.externalDataPath), so nothing is passed
// through an Intent.
package dev.bankor.bof4;

import android.app.NativeActivity;
import android.os.Bundle;
import android.widget.Toast;

import java.io.File;

public class MainActivity extends NativeActivity {
	@Override
	protected void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);

		// The same directory the native side reads: getExternalFilesDir(null).
		File dir = new File(getExternalFilesDir(null), "disc");
		if (!dir.isDirectory() && !dir.mkdirs()) {
			Toast.makeText(this, "cannot make " + dir, Toast.LENGTH_LONG).show();
			return;
		}
		if (!new File(dir, "Breath of Fire IV.cue").isFile()) {
			Toast.makeText(
				this,
				"Copy Breath of Fire IV.cue and its two .bin tracks to " + dir.getAbsolutePath(),
				Toast.LENGTH_LONG
			).show();
		}
	}
}
