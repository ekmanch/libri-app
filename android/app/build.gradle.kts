import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The launcher icon is picked at build time with the dart define APP_ICON:
// `--dart-define=APP_ICON=niagara`. Flutter hands every define to Gradle in the
// `dart-defines` property, each one base64-encoded, separated by commas.
val appIcons = mapOf(
    // The adaptive icon: the peach and paper halves, with a monochrome layer.
    "libri" to ("@mipmap/ic_launcher" to "@mipmap/ic_launcher_round"),
    // The blue outline on nothing, for launchers that show an icon as drawn.
    "niagara" to ("@mipmap/ic_launcher_niagara" to "@mipmap/ic_launcher_niagara"),
)
val appIconName = ((project.findProperty("dart-defines") as String?) ?: "")
    .split(",")
    .filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it)) }
    .lastOrNull { it.startsWith("APP_ICON=") }
    ?.substringAfter("=")
    ?.ifEmpty { null }
    ?: "libri"
val appIcon = appIcons[appIconName]
    ?: throw GradleException(
        "APP_ICON is \"$appIconName\"; it must be one of: ${appIcons.keys.joinToString()}."
    )

android {
    namespace = "com.ekmanch.library_app"
    // flutter_local_notifications compiles against 37.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs core library desugaring.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.ekmanch.library_app"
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
        multiDexEnabled = true
        manifestPlaceholders["appIcon"] = appIcon.first
        manifestPlaceholders["appRoundIcon"] = appIcon.second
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
