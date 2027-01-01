import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}
    val localProperties = Properties()
val retailDeviceTrial = System.getenv("RETAIL_DEVICE_TRIAL") == "1"
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localProperties.load(FileInputStream(localPropertiesFile))
}

val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))

}
android {
    namespace = "com.application.doctorbike"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    packaging {
        jniLibs.pickFirsts.add("lib/*/libc++_shared.so")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }


    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = if (retailDeviceTrial) "com.application.doctorbike.retailtrial" else "com.application.doctorbike"
        manifestPlaceholders["retailAppLabel"] = if (retailDeviceTrial) "Retail Test" else "@string/app_name"
        manifestPlaceholders["retailInvitationScheme"] = if (retailDeviceTrial) "retailtrial" else "drbikeplatform"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a"))
        }
        val tuyaAppKey = localProperties.getProperty("tuya.appKey")
            ?.takeIf { it.isNotBlank() } ?: System.getenv("TUYA_APP_KEY").orEmpty()
        val tuyaAppSecret = localProperties.getProperty("tuya.appSecret")
            ?.takeIf { it.isNotBlank() } ?: System.getenv("TUYA_APP_SECRET").orEmpty()
        require(retailDeviceTrial || (tuyaAppKey.isNotBlank() && tuyaAppSecret.isNotBlank())) {
            "Tuya SDK credentials are missing. Set tuya.appKey/tuya.appSecret in android/local.properties or TUYA_APP_KEY/TUYA_APP_SECRET in the build environment."
        }
        manifestPlaceholders["THING_SMART_APPKEY"] = if (retailDeviceTrial) "" else tuyaAppKey
        manifestPlaceholders["THING_SMART_SECRET"] = if (retailDeviceTrial) "" else tuyaAppSecret
    }
    signingConfigs {
        if (keystorePropertiesFile.exists()) create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            if (keystorePropertiesFile.exists()) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}
if (retailDeviceTrial) {
    tasks.configureEach {
        if (name.endsWith("GoogleServices")) enabled = false
    }
}
dependencies {
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.aar"))))
    implementation("com.alibaba:fastjson:1.1.67.android")
    implementation("com.squareup.okhttp3:okhttp-urlconnection:3.14.9")
    implementation("com.thingclips.smart:thingsmart:7.8.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    implementation("androidx.appcompat:appcompat:1.7.1")
    implementation("androidx.biometric:biometric:1.1.0")
}
