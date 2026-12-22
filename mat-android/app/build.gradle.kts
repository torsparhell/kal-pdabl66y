plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Opplastingsnøkkelen kommer fra GitHub-hemmelighetene (se .github/workflows/mat-android.yml).
// Samme nøkkel som Hjem, Vaner, Løft, 75 Hard og Symptomer (alias «hjem»). Google Play signerer selve appen (Play App Signing).
val nokkelFil = System.getenv("MAT_KEYSTORE")
val nokkelPassord = System.getenv("MAT_KEYSTORE_PASSWORD")

android {
    namespace = "no.sparhell.mat"
    compileSdk = 36

    defaultConfig {
        applicationId = "no.sparhell.mat"
        minSdk = 26
        targetSdk = 36
        // Minutter siden 1970 (22.12.2026): stiger alltid, også når byggingen flyttes til et annet repo eller en annen maskin.
        // Før var det nummeret på kjøringen, og det starter på 1 i et nytt repo – da avviser Google Play oppdateringen.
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
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            if (nokkelFil != null && nokkelPassord != null) signingConfig = signingConfigs.getByName("release")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
    testOptions {
        unitTests.isIncludeAndroidResources = true
        // Robolectric-testene gikk tom for minne med standard 512 MB (Vaner 0.9.0, 15.12.2026: OutOfMemoryError i 8 tester).
        unitTests.all { it.maxHeapSize = "3g" }
    }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2025.06.01")
    implementation(bom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.1")
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("androidx.work:work-runtime-ktx:2.10.1")
    implementation("com.google.android.play:app-update-ktx:2.1.0")
    // Felles kode for Elisabeths apper (chat, innlogging, tema, oppdatering).
    implementation(project(":felles"))
    // Strekkoder: kameraet (CameraX) og ZXing. ZXing tolker på telefonen, uten Google Play-tjenester og uten å sende noe (se README.md).
    implementation("androidx.camera:camera-camera2:1.4.2")
    implementation("androidx.camera:camera-lifecycle:1.4.2")
    implementation("androidx.camera:camera-view:1.4.2")
    implementation("com.google.zxing:core:3.5.3")

    // Skjermbilder med eksempeldata (bare tester).
    testImplementation(bom)
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.15.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.46.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.46.1")
    testImplementation("androidx.compose.ui:ui-test-junit4")
    testImplementation("androidx.test:core-ktx:1.6.1")
    testImplementation("androidx.test.ext:junit:1.2.1")
    testImplementation("androidx.work:work-testing:2.10.1")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

tasks.withType<Test>().configureEach {
    systemProperty("roborazzi.test.record", "true")
    // Funksjonstestene skal si i klartekst hva som feilet (vises i byggeloggen og feilsammendraget).
    testLogging {
        events("failed")
        exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
        showStandardStreams = false
    }
}
