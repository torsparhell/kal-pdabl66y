plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Opplastingsnøkkelen kommer fra GitHub-hemmelighetene (se .github/workflows/marit-android.yml), alias «hjem».
val nokkelFil = System.getenv("MARIT_KEYSTORE")
val nokkelPassord = System.getenv("MARIT_KEYSTORE_PASSWORD")

android {
    namespace = "no.sparhell.marit"
    compileSdk = 36

    defaultConfig {
        applicationId = "no.sparhell.marit"
        minSdk = 26
        targetSdk = 36
        // Minutter siden 1970: stiger alltid.
        versionCode = if (System.getenv("GITHUB_ACTIONS") != null) (System.currentTimeMillis() / 60000).toInt() else 1
        versionName = "0.1.0"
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
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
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
    implementation(platform("androidx.compose:compose-bom:2025.06.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.10.1")
}
