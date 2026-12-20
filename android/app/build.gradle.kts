import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// リリース署名の設定を読み込む。CI では環境変数、ローカルでは android/key.properties を使う。
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

// 環境変数を優先し、空文字なら key.properties の値を使う。
fun signingValue(envName: String, propertyName: String): String? {
    val envValue = System.getenv(envName)
    if (!envValue.isNullOrBlank()) return envValue
    val propertyValue = keystoreProperties.getProperty(propertyName)
    if (!propertyValue.isNullOrBlank()) return propertyValue
    return null
}

val releaseStoreFile = signingValue("ANDROID_KEYSTORE_PATH", "storeFile")
val releaseStorePassword = signingValue("ANDROID_KEYSTORE_PASSWORD", "storePassword")
val releaseKeyAlias = signingValue("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingValue("ANDROID_KEY_PASSWORD", "keyPassword")

// 4 項目のうち 1 つでも設定されているなら、すべて揃っていることを要求する。
// 一部だけ設定された状態で黙ってデバッグ鍵へ落ちるのを防ぐ。
val releaseSigningValues = listOf(
    "ANDROID_KEYSTORE_PATH / storeFile" to releaseStoreFile,
    "ANDROID_KEYSTORE_PASSWORD / storePassword" to releaseStorePassword,
    "ANDROID_KEY_ALIAS / keyAlias" to releaseKeyAlias,
    "ANDROID_KEY_PASSWORD / keyPassword" to releaseKeyPassword,
)
if (releaseSigningValues.any { it.second != null }) {
    val missingSettings = releaseSigningValues.filter { it.second == null }.map { it.first }
    if (missingSettings.isNotEmpty()) {
        throw GradleException(
            "リリース署名の設定が不足しています: ${missingSettings.joinToString(", ")}。" +
                " android/key.properties か環境変数を設定してください。"
        )
    }
}

android {
    namespace = "com.tomadoi.app.sardry"
    // flutter_local_notifications / androidx.core が API 37 以上を要求する
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications が必要とする
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.tomadoi.app.sardry"
        // マニフェストの android:label をチャンネルごとに切り替える。
        manifestPlaceholders["appLabel"] = "Sardry"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 11 (API 30) 以上を必須とする
        minSdk = maxOf(flutter.minSdkVersion, 30)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "channel"
    productFlavors {
        // 配布用（リリース）ビルド。ID は com.tomadoi.app.sardry。
        create("prod") {
            dimension = "channel"
            manifestPlaceholders["appLabel"] = "Sardry"
        }
        // Nightly ビルド。ID は com.tomadoi.app.sardry.nightly。
        create("nightly") {
            dimension = "channel"
            applicationIdSuffix = ".nightly"
            manifestPlaceholders["appLabel"] = "Sardry Nightly"
        }
        // PR ビルド（デバッグチャンネルのリリースビルド）。ID は com.tomadoi.app.sardry.debug。
        // buildType の debug と名前が衝突するため、フレーバー名は pr にする。
        create("pr") {
            dimension = "channel"
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "Sardry Debug"
        }
    }

    signingConfigs {
        val storeFilePath = releaseStoreFile
        if (storeFilePath != null) {
            create("release") {
                storeFile = file(storeFilePath)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            // デバッグビルド。ID は com.tomadoi.app.sardry.debug（prod フレーバー時）。
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "Sardry Debug"
        }
        release {
            // PR ビルド（SARDRY_CHANNEL=debug）はリリース鍵が設定されていても常にデバッグ鍵で署名する。
            if (System.getenv("SARDRY_CHANNEL")?.lowercase() == "debug") {
                signingConfig = signingConfigs.getByName("debug")
            } else {
                val releaseSigningConfig = signingConfigs.findByName("release")
                if (releaseSigningConfig != null) {
                    signingConfig = releaseSigningConfig
                } else {
                    // リリース鍵が無いローカル／フォークビルドはデバッグ鍵で署名する。
                    logger.warn(
                        "リリース署名鍵が未設定のため、デバッグ鍵で署名します（ローカル／フォークビルド向け）。"
                    )
                    signingConfig = signingConfigs.getByName("debug")
                }
            }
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
