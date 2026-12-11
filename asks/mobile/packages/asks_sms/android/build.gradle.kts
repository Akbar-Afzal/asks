group = "com.example.asks_sms"
version = "1.0"

plugins {
    id("com.android.library")
}

android {
    namespace = "com.example.asks_sms"
    compileSdk = flutter.compileSdkVersion

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    implementation("androidx.core:core:1.13.1")
}
