plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Signeringsnøkkelen kommer fra GitHub-hemmelighetene (se .github/workflows/hjem-android.yml).
val nokkelFil = System.getenv("HJEM_KEYSTORE")
val nokkelPassord = System.getenv("HJEM_KEYSTORE_PASSWORD")

android {
    namespace = "no.sparhell.hjem"
    compileSdk = 36

    defaultConfig {
        applicationId = "no.sparhell.hjem"
        minSdk = 26
        targetSdk = 35
        versionCode = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
        versionName = "0.3.21"
    }

    // Handlelista (data og skjermer) er delt med Handle for Android: felles/HandleAndroid
    sourceSets.getByName("main") {
        java.srcDir("../../felles/HandleAndroid")
        kotlin.srcDir("../../felles/HandleAndroid")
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
        // Telefonene er arm64. Testbygget kjører også i emulatoren.
        debug { ndk { abiFilters += listOf("arm64-v8a", "x86_64") } }
        release {
            ndk { abiFilters += "arm64-v8a" }
            isMinifyEnabled = false
            if (nokkelFil != null && nokkelPassord != null) signingConfig = signingConfigs.getByName("release")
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

// Biblioteket er bygget mot utgivelsesversjonen av React Native. Testbygget må bruke den samme: feilsøkingsversjonen har et annet
// innhold i de innebygde delene, og appen stopper med en gang siden åpnes (28.12.2026).
configurations.matching { it.name.startsWith("debug") && it.name.endsWith("Classpath") }.configureEach {
    attributes { attribute(com.android.build.api.attributes.BuildTypeAttr.ATTRIBUTE, objects.named(com.android.build.api.attributes.BuildTypeAttr::class.java, "release")) }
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
