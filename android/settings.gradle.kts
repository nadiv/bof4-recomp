// The Android build's settings: one module, and the repositories the Android
// Gradle plugin comes from.
pluginManagement {
	repositories {
		google()
		mavenCentral()
		gradlePluginPortal()
	}
}

dependencyResolutionManagement {
	repositories {
		google()
		mavenCentral()
	}
}

rootProject.name = "Breath of Fire IV"
include(":app")
