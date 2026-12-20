import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing key, kept out of the repo. CI writes key.properties from
// repository secrets; locally the file is absent and the build falls back to
// the debug key so `flutter run --release` still works. Every release APK is
// signed with the one shared key, so updates install over each other instead
// of forcing an uninstall.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "dev.kuhy.todo"
    // Pinned above `flutter.compileSdkVersion` (36 on Flutter 3.47.2):
    // flutter_secure_storage 11.0.0, which arrives with crdt_sync_flutter
    // v0.3.1, publishes AAR metadata demanding API 37 or later. That in
    // turn needs AGP > 9.1.0, which needs Gradle >= 9.5.0 -- see
    // settings.gradle.kts and gradle-wrapper.properties.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.kuhy.todo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystoreProperties.getProperty("storeFile") != null) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    // lintVital loads a second Kotlin compiler into the gradle daemon and
    // OOMs its metaspace under a lean deploy JVM (phone_deploy's warm daemon,
    // 384m metaspace); its staged build skips it anyway. Lint is advisory here.
    lint {
        checkReleaseBuilds = false
    }

    // Release-APK size: store the native libraries (libflutter.so alone is
    // ~11 MB) deflated inside the APK instead of page-aligned and
    // uncompressed. This is what gets the published asset under 10 MB; the
    // cost is that the installer extracts them, so on-device footprint grows.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            // Falls back to the debug key only when key.properties is absent
            // (a fresh clone or a local run), so `flutter run --release` works.
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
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

// Release APKs are arm64-v8a only (see release-apk.yml). `flutter build
// --target-platform` filters Flutter's own libraries but not the prebuilt
// ones plugins ship in their AARs (libdartjni, and book-guard's tesseract and
// leptonica), so those other-ABI copies are dropped here. Debug keeps every
// ABI: the x86_64 emulator needs them.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll(
            listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**"),
        )
    }
}
