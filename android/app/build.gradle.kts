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

// A nightly version is the real app with a look of its own.
val nightly = live && "NIGHTLY=true" in defines
val look = if (!live) "dev" else if (nightly) "nightly" else null

// Whose links open the app. Only the real app has any: the website names its key in /.well-known/assetlinks.json.
val site = defines.firstOrNull { live && it.startsWith("API=") }?.let { uri(it.removePrefix("API=")).host } ?: "cricket.invalid"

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
        applicationId = "com.gullysquare"
        if (!live) applicationIdSuffix = ".dev"
        if (!live) versionNameSuffix = "-dev"
        manifestPlaceholders["label"] = if (live) "GullySquare" else "GullySquare Dev"
        manifestPlaceholders["icon"] = listOfNotNull("@mipmap/ic_launcher", look).joinToString("_")
        manifestPlaceholders["start"] = "@style/LaunchTheme" + look.orEmpty().replaceFirstChar { it.uppercase() }
        manifestPlaceholders["site"] = site
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("boolean", "UPDATES", "$updates")
    }

    // The app is downloaded from the site: packed native code halves the file, and Android unpacks it once.
    packaging {
        jniLibs.useLegacyPackaging = true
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
