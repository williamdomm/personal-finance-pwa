plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.williamdomm.personalfinance"
    compileSdk = 37 // receive_sharing_intent needs 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Same id as v1, so v2 installs over it.
        applicationId = "io.github.williamdomm.personalfinance"
        // ML Kit GenAI and notification access need Android 8+ (NFR-050).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Side-load key committed on purpose (same as v1) so updates install over the previous
    // version. Use a private key from CI secrets before publishing to Google Play.
    signingConfigs {
        create("sideload") {
            storeFile = file("sideload.keystore")
            storePassword = "finance-sideload"
            keyAlias = "finance"
            keyPassword = "finance-sideload"
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("sideload")
        }
        release {
            signingConfig = signingConfigs.getByName("sideload")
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
    // local_auth (app lock) needs an AppCompat launch theme to avoid crashes on Android 8.
    implementation("androidx.appcompat:appcompat:1.7.1")
}
