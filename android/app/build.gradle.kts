import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 讀取本機 key.properties；不存在時 fallback 到環境變數（給 CI 用）
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasKeystoreFile = keystorePropertiesFile.exists()
if (hasKeystoreFile) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

fun keystoreValue(key: String, env: String): String? {
    return keystoreProperties.getProperty(key) ?: System.getenv(env)
}

val signingStoreFile = keystoreValue("storeFile", "ANDROID_KEYSTORE_PATH")
val signingStorePassword = keystoreValue("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val signingKeyAlias = keystoreValue("keyAlias", "ANDROID_KEY_ALIAS")
val signingKeyPassword = keystoreValue("keyPassword", "ANDROID_KEY_PASSWORD")

// 測試版（可與正式版並存安裝）：flutter build apk --release -P dev=true
// - applicationId 加 .dev、桌面名稱「童行動動腦 DEV」
// - 用 debug 金鑰簽章（不會跟正式版搞混，也不需要正式金鑰）
// - 不送使用數據：google-services.json 沒有 .dev 的設定，不處理（見下方 tasks），
//   Dart 端仍會用 firebase_options 初始化 Firebase，所以另外在 manifest 關掉 Analytics
val isDevBuild = project.hasProperty("dev")

val hasReleaseSigning = signingStoreFile != null &&
    signingStorePassword != null &&
    signingKeyAlias != null &&
    signingKeyPassword != null

android {
    namespace = "com.abstreamace.kidpuzzle"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.abstreamace.kidpuzzle"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        if (isDevBuild) applicationIdSuffix = ".dev"
        manifestPlaceholders["appLabel"] = if (isDevBuild) "童行動動腦 DEV" else "童行動動腦"
        manifestPlaceholders["analyticsDeactivated"] = isDevBuild.toString()
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                // storeFile 解析路徑：本機 key.properties 寫 keystore/kid-puzzle.jks
                // 是相對於 android/ 的；CI 走環境變數時是絕對路徑。
                storeFile = if (hasKeystoreFile) {
                    rootProject.file(signingStoreFile!!)
                } else {
                    file(signingStoreFile!!)
                }
                storePassword = signingStorePassword
                keyAlias = signingKeyAlias
                keyPassword = signingKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // 有 release 簽署設定就用；沒有就 fallback 到 debug keys
            // （讓 `flutter run --release` 在沒有 keystore 的環境也能跑）
            signingConfig = if (hasReleaseSigning && !isDevBuild) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

// 測試版的 applicationId 在 google-services.json 裡沒有對應的設定，處理會失敗；改成只刪除自己的輸出。
// 不能只設 enabled = false：之前建置留下的 values.xml 會原封不動被合併進去（童行選一選踩過）。
if (isDevBuild) {
    tasks.configureEach {
        if (name.startsWith("process") && name.endsWith("GoogleServices")) {
            actions.clear()
            doLast { outputs.files.forEach { it.deleteRecursively() } }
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
    // 閃退回報（ExitReporter）直接用原生 Firebase SDK 送 app_exit。firebase_analytics 外掛把
    // firebase-analytics 宣告成 implementation，App 這層編譯時看不到，所以另外加。
    // BoM 版本跟 firebase_core 外掛的 FirebaseSDKVersion 一致（不一致時 Gradle 會取較新的）。
    implementation(platform("com.google.firebase:firebase-bom:34.19.0"))
    implementation("com.google.firebase:firebase-analytics")
}
