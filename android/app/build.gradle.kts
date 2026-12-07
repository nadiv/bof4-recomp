// The Android app for Breath of Fire IV.
//
// There is no Compose and no Kotlin plugin: the game is a native library and
// the activity is a stub, so the build is a single module with the Java toolchain
// and no other dependencies. That keeps the APK reproducible and the build
// small, and it means the only thing the toolchain has to download is the
// Android Gradle plugin itself.
plugins {
	id("com.android.application") version "8.7.3"
}

android {
	namespace = "dev.bankor.bof4"
	compileSdk = 35

	defaultConfig {
		applicationId = "dev.bankor.bof4"
		minSdk = 29
		targetSdk = 35
		versionCode = 1
		versionName = "1.0"

		ndk {
			// The port is arm64 only: the recompiler's ARM64 backend and the
			// SDL2 build both target arm64-v8a.
			abiFilters += "arm64-v8a"
		}
	}

	// SDL's Android host lives in its source tree, outside the app module.
	// Compile it as Java sources instead of forking/modifying its framework.
	sourceSets["main"].java.srcDirs(
		"app/src/main/java",
		"../third_party/SDL2-2.30.9/android-project/app/src/main/java",
	)

	// The native library and SDL2's are put in jniLibs by
	// port/build-android.sh, which builds both. Nothing is compiled here.
	sourceSets["main"].jniLibs.srcDirs("app/src/main/jniLibs")

	// The launcher icon: the foreground drawn from the player's disc by
	// port/build-android.sh (bof4tools app-icon) when it could, else the plain
	// one in the tree, which holds none of the game's art.
	sourceSets["main"].res.srcDir(
		if (file("src/icon/res").isDirectory) "src/icon/res" else "src/fallback/res"
	)

	buildTypes {
		release {
			isMinifyEnabled = false
		}
	}

	compileOptions {
		sourceCompatibility = JavaVersion.VERSION_17
		targetCompatibility = JavaVersion.VERSION_17
	}
}

androidComponents {
	onVariants(selector().all()) { variant ->
		variant.packaging.resources.excludes.add("META-INF/*.version")
	}
}
