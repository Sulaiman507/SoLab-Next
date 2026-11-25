pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        val flutterSdkPath = properties.getProperty("flutter.sdk")
        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
        flutterSdkPath
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    // AGP 9 has built-in Kotlin (android.builtInKotlin=true): the
    // org.jetbrains.kotlin.android plugin declaration is removed, per
    // developer.android.com/build/migrate-to-built-in-kotlin. The Kotlin
    // version now comes from AGP's bundled Kotlin Gradle plugin.
}

include(":app")
// bootstrap-demo is a local-only demo module (not in the repo). Gradle 9
// refuses to configure an included project whose directory does not exist,
// so include it only when the directory is present.
if (file("bootstrap-demo").exists()) {
    include(":bootstrap-demo")
}
