plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Week 14: google-services.json berisi API key Firebase sehingga tidak
// di-commit. Tanpa file itu (CI fork, clone baru) aplikasi tetap dibangun
// tanpa Firebase dan telemetri menjadi no-op.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
} else {
    logger.lifecycle("google-services.json tidak ada: build tanpa Firebase")
}

// Week 15 (SEC-007): release ditandatangani upload keystore milik pemilik
// repo. Lokasi dan password hanya datang dari environment (di CI dari
// secret), tidak pernah dari file yang di-commit. Tanpa environment itu
// (PR dari fork, build lokal) release jatuh ke debug key, dan CI menolak
// tag rilis yang masih memakai debug key.
val uploadStoreFile: String? = System.getenv("UPLOAD_STORE_FILE")?.takeIf { it.isNotBlank() }
if (uploadStoreFile == null) {
    logger.lifecycle("UPLOAD_STORE_FILE tidak diset: release ditandatangani debug key")
}

android {
    namespace = "com.example.week5_offline_notes"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.week5_offline_notes"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadStoreFile != null) {
            create("upload") {
                storeFile = file(uploadStoreFile)
                storePassword = System.getenv("UPLOAD_STORE_PASSWORD")
                keyAlias = System.getenv("UPLOAD_KEY_ALIAS") ?: "upload"
                // Keystore PKCS12: password kunci sama dengan password store.
                keyPassword = System.getenv("UPLOAD_STORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (uploadStoreFile != null) {
                    signingConfigs.getByName("upload")
                } else {
                    signingConfigs.getByName("debug")
                }
            // Kandidat beta (-Pbeta=true) dipasang sebagai aplikasi terpisah
            // (.beta) sehingga tidak menimpa aplikasi dan data catatan asli.
            if (project.hasProperty("beta")) {
                applicationIdSuffix = ".beta"
            }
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
