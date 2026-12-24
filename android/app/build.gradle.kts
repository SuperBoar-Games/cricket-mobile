import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Flutter hands over its --dart-define values, so that the app and its permissions cannot disagree.
val updates = (findProperty("dart-defines") as String?).orEmpty().split(",")
    .map { String(Base64.getDecoder().decode(it)) }
    .any { it.startsWith("RELEASES=") && it != "RELEASES=" }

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
        // The real id is still to be chosen.
        applicationId = "com.example.cricket"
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
            val key = signing("CRICKET_KEY")
            signingConfig = if (key == null) {
                logger.warn("WARNING: signed with this computer's debug key. Phones refuse it as an update of a released app. See README.md, Releases.")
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
