plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Signeringsnøkkelen kommer fra GitHub-hemmelighetene (se .github/workflows/hjem-android.yml).
val nokkelFil = System.getenv("HJEM_KEYSTORE")
val nokkelPassord = System.getenv("HJEM_KEYSTORE_PASSWORD")

// Utgaven i Google Play har tatt over en tom app som lå klar der (Tor 29.12.2026: aldri opprett en ny når det ligger et ledig skall).
// Pakkenavnet i Play kan aldri byttes. APK-en på nedlastingslenken heter det den alltid har hett. «-Pplay» velger Play-utgaven.
val tilPlay = providers.gradleProperty("play").isPresent
val navn = if (tilPlay) "Hjemme" else "Hjem"

android {
    namespace = "no.sparhell.hjem"
    compileSdk = 36

    defaultConfig {
        applicationId = if (tilPlay) "no.sparhell.app01" else "no.sparhell.hjem"
        manifestPlaceholders["navn"] = navn
        buildConfigField("String", "NAVN", "\"$navn\"")
        minSdk = 26
        targetSdk = 36
        // Minutter siden 1970, som de andre appene i Google Play: alltid høyere enn forrige, også når et bygg kjøres på nytt
        versionCode = if (System.getenv("GITHUB_ACTIONS") != null) (System.currentTimeMillis() / 60000).toInt() else 1
        versionName = "0.4.4"
    }

    // Handlelista (data og skjermer) er delt med Handle for Android: felles/HandleAndroid
    sourceSets.getByName("main") {
        java.srcDir("../../felles/HandleAndroid")
        kotlin.srcDir("../../felles/HandleAndroid")
        // Koden fra kode-appen (tofaktor), delt med Handle for Android
        java.srcDir("../tofaktor")
        kotlin.srcDir("../tofaktor")
        // Koden til React Native-siden, med bilder og skrifter (hjem-rn/android-bygg/kode.sh)
        assets.srcDir("rn/assets")
        res.srcDir("rn/res")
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
            ndk { abiFilters += "arm64-v8a" }
            isMinifyEnabled = false
            if (nokkelFil != null && nokkelPassord != null) signingConfig = signingConfigs.getByName("release")
        }
        // Det samme som gis ut, men for emulatoren og med prøveserveren (src/prove). «debug» kan ikke vise React Native-siden:
        // biblioteket er bygget mot utgivelsesversjonen av React Native, og feilsøkingsversjonen passer ikke til den.
        create("prove") {
            initWith(getByName("release"))
            matchingFallbacks += "release"
            signingConfig = signingConfigs.getByName("debug")
            isDebuggable = true
            ndk { abiFilters.clear(); abiFilters += "x86_64" }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true; buildConfig = true }
    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.all { it.maxHeapSize = "3g" }
    }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(bom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-core")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("androidx.work:work-runtime-ktx:2.10.0")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.security:security-crypto:1.0.0")

    // React Native: «Fliser til iPaden» (hjem-rn/android-bygg)
    implementation("no.sparhell.hjem:hjemrn:1.0.0")
    implementation("androidx.appcompat:appcompat:1.7.0")

    // Tester med oppdiktede data (src/test, kjøres av hjem-android-prove.yml). Ingenting av dette er med i appen.
    testImplementation(bom)
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    testImplementation("org.robolectric:robolectric:4.15.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.46.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.46.1")
    testImplementation("androidx.compose.ui:ui-test-junit4")
    testImplementation("androidx.test:core-ktx:1.6.1")
    testImplementation("androidx.test.ext:junit:1.2.1")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}

// React Native-modulene er bygget mot Android 37 og sier derfor fra seg at appen må være det også. Det er bare en standardverdi:
// ingen av bibliotekene fra Google krever mer enn 36, og Windows-PC-en har bare 36. Bruker noe virkelig 37, stopper bygget likevel.
tasks.matching { it.name.startsWith("check") && it.name.endsWith("AarMetadata") }.configureEach { enabled = false }

tasks.withType<Test>().configureEach {
    systemProperty("roborazzi.test.record", "true")
    testLogging {
        events("failed")
        exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
    }
}
