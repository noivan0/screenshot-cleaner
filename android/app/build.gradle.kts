plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.kimdoosi.sievly"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.kimdoosi.sievly"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
        // en/ko만 포함해 APK를 가볍게 유지한다.
        resourceConfigurations += listOf("en", "ko")
        // 원스토어 라이선스 키(공개키)는 콘솔 등록 후 발급된다. 레포에 넣지 않고
        // 빌드 환경변수로 주입한다. 비어 있으면 서명 검증 없이 동작한다.
        buildConfigField(
            "String",
            "ONESTORE_LICENSE_KEY",
            "\"" + (System.getenv("SIEVLY_ONESTORE_LICENSE_KEY") ?: "") + "\"",
        )
    }

    signingConfigs {
        // 릴리스 서명은 환경변수로만 주입한다. 키스토어·비밀번호는 레포에 없다.
        create("release") {
            val ksPath = System.getenv("SIEVLY_KEYSTORE_PATH")
            if (ksPath != null) {
                storeFile = file(ksPath)
                storePassword = System.getenv("SIEVLY_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("SIEVLY_KEY_ALIAS") ?: "sievly"
                keyPassword = System.getenv("SIEVLY_KEY_PASSWORD")
                    ?: System.getenv("SIEVLY_KEYSTORE_PASSWORD")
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
                "proguard-rules.pro",
            )
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.biometric:biometric:1.1.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    // ML Kit 온디바이스 OCR — 모델 번들 포함(다운로드·네트워크 없음).
    // 한국어 인식기는 라틴 문자도 함께 읽는다.
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    implementation("com.google.mlkit:text-recognition:16.0.1")
    // Samsung IAP — 갤럭시 스토어 결제. Maven Central 공식 배포.
    implementation("com.samsung.developer:iap:6.6.0")
    // 원스토어 IAP SDK v21 — 원스토어 결제. 공식 배포본.
    implementation("com.onestorecorp.sdk:sdk-iap:21.04.00")

    testImplementation("junit:junit:4.13.2")
}
