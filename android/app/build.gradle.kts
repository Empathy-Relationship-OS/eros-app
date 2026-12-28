import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key that signs releases, from android/key.properties. That file and the keystore are
// never committed: README.md, "Android release signing".
val uploadKeyFile = rootProject.file("key.properties")
val uploadKey = Properties().apply {
    if (uploadKeyFile.exists()) uploadKeyFile.inputStream().use { load(it) }
}

fun uploadKeyValue(name: String): String =
    uploadKey.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("android/key.properties has no $name. See README.md, \"Android release signing\".")

android {
    namespace = "com.eros.eros_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.eros.eros_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadKeyFile.exists()) {
            create("release") {
                storeFile = rootProject.file(uploadKeyValue("storeFile"))
                storePassword = uploadKeyValue("storePassword")
                keyAlias = uploadKeyValue("keyAlias")
                keyPassword = uploadKeyValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Without the upload key, the debug key: `flutter run --release` works on any machine.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
}

// A bundle is only for Google Play, which rejects the debug key
gradle.taskGraph.whenReady {
    if (!uploadKeyFile.exists() && allTasks.any { it.name == "bundleRelease" }) {
        throw GradleException(
            "A Google Play bundle needs the upload key, and android/key.properties doesn't exist. " +
                "See README.md, \"Android release signing\".",
        )
    }
}

flutter {
    source = "../.."
}
