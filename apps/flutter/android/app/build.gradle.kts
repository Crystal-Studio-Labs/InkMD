import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.crystal.studio.labs.inkmd"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        applicationId = "com.crystal.studio.labs.inkmd"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. To avoid INSTALL_FAILED_VERSION_DOWNGRADE when
        // upgrading from split-ABI APKs, release builds and the direct updater always match
        // the device ABI asset rather than mixing Universal (un-offset) and split APKs.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "dist"
    productFlavors {
        create("play") {
            dimension = "dist"
            buildConfigField("String", "INKMD_DIST_FLAVOR", "\"play\"")
        }
        create("direct") {
            dimension = "dist"
            buildConfigField("String", "INKMD_DIST_FLAVOR", "\"direct\"")
        }
    }

    signingConfigs {
        val storeFilePath = keystoreProperties.getProperty("storeFile")
        val keyAliasProp = keystoreProperties.getProperty("keyAlias")
        val keyPasswordProp = keystoreProperties.getProperty("keyPassword")
        val storePasswordProp = keystoreProperties.getProperty("storePassword")
        val hasAllProps = !storeFilePath.isNullOrBlank() &&
            !keyAliasProp.isNullOrBlank() &&
            !keyPasswordProp.isNullOrBlank() &&
            !storePasswordProp.isNullOrBlank()
        if (hasAllProps && file(storeFilePath).exists()) {
            create("release") {
                keyAlias = keyAliasProp
                keyPassword = keyPasswordProp
                storeFile = file(storeFilePath)
                storePassword = storePasswordProp
            }
        }
    }

    val isReleaseBuildRequested = gradle.startParameter.taskNames.any { task ->
        task.contains("Release", ignoreCase = true) ||
            task.equals("bundle", ignoreCase = true)
    }
    if (isReleaseBuildRequested && signingConfigs.findByName("release") == null) {
        throw GradleException(
            "Release build aborted: missing valid release signing config in android/key.properties " +
                "(requires existing storeFile, storePassword, keyAlias, and keyPassword). " +
                "Refusing to fall back to debug signing."
        )
    }

    buildTypes {
        release {
            val releaseSigning = signingConfigs.findByName("release")
            if (releaseSigning != null) {
                signingConfig = releaseSigning
            }
            isMinifyEnabled = false
            isShrinkResources = false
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
