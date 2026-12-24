import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Both files are optional and never in git (docs/PLAN.md, task 0.9; README, "Signing and Firebase").
// Without key.properties the app is signed with this computer's own debug key.
// Without google-services.json push and Google sign-in are off.
val sharedKeys =
    Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    namespace = "com.edrakteam.edrak"
    // Several plugins ask for 37 to build against. What the app runs as stays targetSdk 36.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs it: newer Java time functions on older phones.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Never changes after the first store upload (Q8).
        applicationId = "com.edrakteam.edrak"
        minSdk = 26
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        for (name in listOf("debug", "release")) {
            val store = sharedKeys.getProperty("$name.storeFile") ?: continue
            maybeCreate(name).apply {
                storeFile = rootProject.file(store)
                storePassword = sharedKeys.getProperty("$name.storePassword")
                keyAlias = sharedKeys.getProperty("$name.keyAlias")
                keyPassword = sharedKeys.getProperty("$name.keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
