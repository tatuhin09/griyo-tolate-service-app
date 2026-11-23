import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// The development ID stays registered with Firebase during migration.
// Production builds must explicitly select their registered application ID.
val productionApplicationId = providers.gradleProperty("GRIYO_APPLICATION_ID")
    .orElse(providers.environmentVariable("GRIYO_APPLICATION_ID"))
    .orNull?.trim()

val releaseProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.exists()) {
        propertiesFile.inputStream().use { load(it) }
    }
}
val releaseKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val hasReleaseSigning = releaseKeys.all {
    !releaseProperties.getProperty(it).isNullOrBlank()
}

val verifyGriyoRelease = tasks.register("verifyGriyoReleaseConfiguration") {
    doLast {
        val appId = productionApplicationId.orEmpty()
        require(appId.isNotBlank() &&
            !appId.startsWith("com.example.") &&
            Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+")
                .matches(appId)) {
            "Set GRIYO_APPLICATION_ID to your production Firebase-registered ID. See docs/STEP1_SETUP.md."
        }
        require(hasReleaseSigning) {
            "Release signing requires android/key.properties; debug signing is not allowed."
        }
        require(rootProject.file(releaseProperties.getProperty("storeFile")).isFile) {
            "The configured release keystore does not exist."
        }
        require(releaseProperties.getProperty("keyAlias") != "androiddebugkey") {
            "The Android debug key cannot be used for a Griyo release."
        }
    }
}

android {
    namespace = "com.example.tolet_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = productionApplicationId ?: "com.example.tolet_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("griyoRelease") {
                storeFile = rootProject.file(releaseProperties.getProperty("storeFile"))
                storePassword = releaseProperties.getProperty("storePassword")
                keyAlias = releaseProperties.getProperty("keyAlias")
                keyPassword = releaseProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("griyoRelease")
            } else {
                null
            }
        }
    }
}

// Protect all release entrypoints, including APK, bundle and install tasks.
tasks.configureEach {
    if (name.contains("Release", ignoreCase = true) &&
        name != "verifyGriyoReleaseConfiguration") {
        dependsOn(verifyGriyoRelease)
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

configurations.all {
    resolutionStrategy {
        force("androidx.annotation:annotation:1.7.0")
    }
}

flutter {
    source = "../.."
}
