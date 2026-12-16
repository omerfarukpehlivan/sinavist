import java.util.Base64
import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// `flutter build ... --dart-define=K=V` (veya `--dart-define-from-file`) değerleri
// Gradle'a base64 kodlu `dart-defines` özelliği olarak gelir. AdMob uygulama
// kimliği manifest'e buradan yazılır; böylece gerçek kimlik depoya girmez.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.filter { it.isNotBlank() }
        ?.mapNotNull {
            // `java` adı Gradle Kotlin DSL'de Java eklenti ayarlarını gösterdiği için
            // Base64 dosya başında içe aktarılır (tam nitelikli ad çözülmez).
            val decoded = String(Base64.getDecoder().decode(it))
            val eq = decoded.indexOf('=')
            if (eq > 0) decoded.substring(0, eq) to decoded.substring(eq + 1) else null
        }
        ?.toMap()
        ?: emptyMap()

// Google'ın herkese açık AdMob test uygulama kimliği (yalnızca debug / yerel APK).
val admobTestAppId = "ca-app-pub-3940256099942544~3347511713"

// Play Store'a yüklenen paket (AAB) derleniyor mu? `flutter build appbundle`
// Gradle'da `bundleRelease` görevini çalıştırır.
val isStoreBundleBuild = gradle.startParameter.taskNames.any {
    it.contains("bundleRelease", ignoreCase = true)
}

if (isStoreBundleBuild) {
    val missing = mutableListOf<String>()
    if (!keystorePropertiesFile.exists()) missing += "android/key.properties (yükleme anahtarı)"
    listOf(
        "ADMOB_ANDROID_APP_ID",
        "ADMOB_ANDROID_REWARDED_ID",
        "REVENUECAT_ANDROID_KEY",
        "GOOGLE_WEB_CLIENT_ID",
    ).forEach { key -> if (dartDefines[key].isNullOrBlank()) missing += "--dart-define $key" }
    if (missing.isNotEmpty()) {
        throw GradleException(
            "Mağaza paketi (AAB) eksik yapılandırmayla derlenemez:\n  - " +
                missing.joinToString("\n  - ") +
                "\nAyrıntı: docs/release_build.md",
        )
    }
}

android {
    namespace = "com.sinavist.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.sinavist.app"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["admobAppId"] =
            dartDefines["ADMOB_ANDROID_APP_ID"]?.takeIf { it.isNotBlank() } ?: admobTestAppId
    }

    signingConfigs {
        create("release") {
            val keyAliasProp = keystoreProperties.getProperty("keyAlias")
            val keyPasswordProp = keystoreProperties.getProperty("keyPassword")
            val storeFileProp = keystoreProperties.getProperty("storeFile")
            val storePasswordProp = keystoreProperties.getProperty("storePassword")

            if (keystorePropertiesFile.exists() && keyAliasProp != null && storeFileProp != null) {
                keyAlias = keyAliasProp
                keyPassword = keyPasswordProp
                val storeF = if (file(storeFileProp).exists()) file(storeFileProp) else rootProject.file(storeFileProp)
                storeFile = storeF
                storePassword = storePasswordProp
            } else {
                // Yalnızca yerel release APK denemeleri için (ör. `flutter run --release`).
                // Mağaza paketi (AAB) bu yola düşmez; yukarıdaki kontrol derlemeyi durdurur.
                val debugConfig = signingConfigs.getByName("debug")
                keyAlias = debugConfig.keyAlias
                keyPassword = debugConfig.keyPassword
                storeFile = debugConfig.storeFile
                storePassword = debugConfig.storePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
