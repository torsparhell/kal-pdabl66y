plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Signeringsnøkkelen kommer fra GitHub-hemmelighetene (se .github/workflows/handle-android.yml).
val nokkelFil = System.getenv("HANDLE_KEYSTORE")
val nokkelPassord = System.getenv("HANDLE_KEYSTORE_PASSWORD")

// Play-utgaven til Elisabeth (30.12.2026) går ut under den tomme appen som lå klar (e2, pakken no.sparhell.app04).
val playPakke: String? = System.getenv("HANDLE_PLAY_PAKKE")

android {
    namespace = "no.sparhell.handle"
    compileSdk = 36

    defaultConfig {
        applicationId = playPakke ?: "no.sparhell.handle"
        minSdk = 26
        targetSdk = if (playPakke != null) 36 else 35
        // Play: minutter siden 1970, som den tomme appen brukte, så koden alltid stiger.
        versionCode = if (playPakke != null) (System.currentTimeMillis() / 60000).toInt() else (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
        versionName = "1.0.8"
    }

    // Selve lista (data og skjermer) er delt med Hjem for Android: felles/HandleAndroid
    sourceSets.getByName("main") {
        java.srcDir("../../felles/HandleAndroid")
        kotlin.srcDir("../../felles/HandleAndroid")
        // Koden fra kode-appen (tofaktor), delt med Hjem for Android
        java.srcDir("../../hjem-android/tofaktor")
        kotlin.srcDir("../../hjem-android/tofaktor")
    }

    signingConfigs {
        if (nokkelFil != null && nokkelPassord != null) {
            create("release") {
                storeFile = file(nokkelFil)
                storePassword = nokkelPassord
                keyAlias = "hjem"
                keyPassword = nokkelPassord
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            if (nokkelFil != null && nokkelPassord != null) signingConfig = signingConfigs.getByName("release")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(bom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.security:security-crypto:1.0.0")
}
