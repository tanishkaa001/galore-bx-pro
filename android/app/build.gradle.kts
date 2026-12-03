plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.moko.ft.nordic"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.galore.bxpro"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // MKBleLib:1.0.0-beacon requires minSdk 26+
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
    // Bundles Nordic DFU used by DfuServiceNordic / MainActivity native bridge.
    implementation("com.github.MOKO-Android-Base-Library:MKBleLib:1.0.0-beacon")
    implementation("androidx.localbroadcastmanager:localbroadcastmanager:1.1.0")
}

// nordic_dfu (kept for iOS) transitively pulls no.nordicsemi.android:dfu:2.11.0.
// Exclude it from the app so only MKBleLib's bundled DFU classes are packaged.
configurations.configureEach {
    exclude(group = "no.nordicsemi.android", module = "dfu")
}
