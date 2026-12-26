import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flutter hands over its --dart-define values, so that the app and its permissions cannot disagree.
val defines = (findProperty("dart-defines") as String?).orEmpty().split(",").map { String(Base64.getDecoder().decode(it)) }
val updates = defines.any { it.startsWith("RELEASES=") && it != "RELEASES=" }

// The live server alone has https. Any other build is an app of its own, which stands beside the real one on a phone.
val live = defines.any { it.startsWith("API=https://") }

val signing = Properties().apply {
    File(System.getProperty("user.home"), ".cricket/key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}
fun signing(name: String): String? = System.getenv(name)?.ifEmpty { null } ?: signing.getProperty(name)

android {
    namespace = "com.example.cricket"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    androidResources {
        noCompress += listOf("wav", "m4a") // SoundPool opens them inside the package.
    }

    defaultConfig {
        // Never to be changed: Android takes another id for another app.
        applicationId = "com.superboar.cricket"
        if (!live) applicationIdSuffix = ".dev"
        manifestPlaceholders["label"] = if (live) "Cricket Dynasty" else "Cricket Dev"
        manifestPlaceholders["icon"] = if (live) "@mipmap/ic_launcher" else "@mipmap/ic_launcher_dev"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("boolean", "UPDATES", "$updates")
    }

    buildFeatures {
        buildConfig = true
    }

    buildTypes {
        release {
            val key = if (live) signing("CRICKET_KEY") else null
            signingConfig = if (key == null) {
                if (live) logger.warn("WARNING: signed with this computer's debug key. Phones refuse it as an update of a released app. See README.md, Releases.")
                signingConfigs.getByName("debug")
            } else {
                signingConfigs.create("release") {
                    storeFile = File(key)
                    storePassword = signing("CRICKET_KEY_PASSWORD")
                    keyAlias = "cricket"
                    keyPassword = storePassword
                }
            }
        }
    }
}

androidComponents {
    onVariants { if (updates) it.sources.manifests.addStaticManifestFile("src/updates/AndroidManifest.xml") }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
