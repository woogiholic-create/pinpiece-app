plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.park.travel_photo"
    compileSdk = flutter.compileSdkVersion
    // ndkVersion removed: no native compile, prebuilt Flutter engine

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.park.travel_photo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // 고정 릴리스 서명: CI 시크릿의 키스토어로 항상 같은 키로 서명한다.
    // (디버그 키는 CI마다 새로 생겨 덮어 설치가 안 됐음)
    signingConfigs {
        create("release") {
            val ksPath = System.getenv("PINPIECE_KEYSTORE_PATH")
            if (ksPath != null) {
                storeFile = file(ksPath)
                storePassword = System.getenv("PINPIECE_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("PINPIECE_KEY_ALIAS") ?: "pinpiece"
                keyPassword = System.getenv("PINPIECE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (System.getenv("PINPIECE_KEYSTORE_PATH") != null) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // 무료 카운터를 재설치 후에도 유지 (Block Store).
    implementation("com.google.android.gms:play-services-auth-blockstore:16.4.0")
}
