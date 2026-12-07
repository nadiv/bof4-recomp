// Starts the game over: ends the game's process and launches the app anew.
//
// It runs in a process of its own (the manifest's android:process), so it
// outlives the one it ends. The old process must be gone before the app is
// launched: with it alive the system would start the new activity inside it,
// among the old library's state.
package dev.bankor.bof4;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Process;

public class RestartActivity extends Activity {
	static final String PID = "pid";

	@Override
	protected void onCreate(Bundle savedInstanceState) {
		super.onCreate(savedInstanceState);

		int pid = getIntent().getIntExtra(PID, -1);
		if (pid > 0 && pid != Process.myPid()) {
			Process.killProcess(pid);
		}
		Intent launch = getPackageManager().getLaunchIntentForPackage(getPackageName());
		if (launch != null) {
			launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
			startActivity(launch);
		}
		finish();
		// This helper's process too.
		Runtime.getRuntime().exit(0);
	}
}
