import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing. android/key.properties is created by
// tool/setup_android_signing.sh locally and by the release workflow; it is
// never committed. Without it a release build gets the debug key: fine for
// testing, but it cannot update an installed release.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

/** 1.4.2 -> 10402, so every release counts up without a separate number to maintain. */
fun versionCodeOf(name: String): Int {
    val (major, minor, patch) = name.substringBefore('-').substringBefore('+').split('.').map { it.toInt() }
    require(minor < 100 && patch < 100) { "Minor and patch versions must stay below 100: $name" }
    return major * 10000 + minor * 100 + patch
}

android {
    namespace = "io.github.hhandoo.handu_link"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.hhandoo.handu_connection_manager"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = versionCodeOf(flutter.versionName)
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keyProperties.containsKey("storeFile")) {
            create("release") {
                storeFile = file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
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
    // FileProvider, to hand a downloaded update to the system installer.
    implementation("androidx.core:core:1.13.1")
    // AppCompat themes for FlutterFragmentActivity, which the fingerprint
    // prompt (local_auth's BiometricPrompt) needs.
    implementation("androidx.appcompat:appcompat:1.7.0")
}
