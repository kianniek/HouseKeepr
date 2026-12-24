plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.kianhamidi.housekeepr.wear"
    compileSdk = 36

    defaultConfig {
        // Must match :app applicationId for Wearable Data Layer pairing.
        applicationId = "com.kianhamidi.housekeepr"
        minSdk = 30
        targetSdk = 34
        versionCode = 1
        versionName = "0.0.99"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.05.00")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material:material-icons-extended")

    val wearComposeVersion = "1.5.6"
    implementation("androidx.wear.compose:compose-material3:$wearComposeVersion")
    implementation("androidx.wear.compose:compose-foundation:$wearComposeVersion")
    implementation("androidx.wear.compose:compose-navigation:$wearComposeVersion")
    implementation("androidx.wear.compose:compose-ui-tooling:$wearComposeVersion")

    val protoLayoutVersion = "1.3.0"
    implementation("androidx.wear.protolayout:protolayout-material3:$protoLayoutVersion")
    implementation("androidx.wear.protolayout:protolayout:$protoLayoutVersion")
    implementation("androidx.wear.protolayout:protolayout-expression:$protoLayoutVersion")
    implementation("androidx.wear.tiles:tiles:1.5.0")

    implementation("androidx.wear.watchface:watchface-complications-data-source-ktx:1.2.1")

    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.datastore:datastore-preferences:1.1.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.10.2")

    debugImplementation("androidx.compose.ui:ui-tooling")
}
