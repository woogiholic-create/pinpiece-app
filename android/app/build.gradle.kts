plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.travel.pinpiece"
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
        applicationId = "app.travel.pinpiece"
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
            // L-3: 키스토어 없이 릴리스를 만들면 디버그 키로 조용히
            // 서명돼 Play 업로드·덮어 설치가 안 된다. 릴리스 작업이면
            // 중단하고, 로컬 확인은 PINPIECE_ALLOW_DEBUG_SIGNING=1로만 허용.
            val hasKeystore = System.getenv("PINPIECE_KEYSTORE_PATH") != null
            val allowDebug =
                System.getenv("PINPIECE_ALLOW_DEBUG_SIGNING") == "1"
            val releaseTask = gradle.startParameter.taskNames.any {
                it.contains("Release", ignoreCase = true)
            }
            if (!hasKeystore && !allowDebug && releaseTask) {
                throw GradleException(
                    "PINPIECE_KEYSTORE_PATH가 없어 릴리스 빌드를 중단합니다. " +
                        "고정 서명 키스토어를 지정하거나, 로컬 확인용이면 " +
                        "PINPIECE_ALLOW_DEBUG_SIGNING=1을 설정하세요."
                )
            }
            signingConfig = if (hasKeystore) {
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
