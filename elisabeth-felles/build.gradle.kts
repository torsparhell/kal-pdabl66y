// Felles kode for Elisabeths Android-apper (Tor 21.12.2026). Tas inn i en app slik i settings.gradle.kts:
//   include(":felles"); project(":felles").projectDir = file("../elisabeth-felles")
// og i app/build.gradle.kts: implementation(project(":felles")).
// Endrer du noe her, bygger alle appene som bruker modulen (se workflowene, «paths»).
plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "no.sparhell.felles"
    compileSdk = 36
    defaultConfig { minSdk = 26 }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2025.06.01")
    api(bom)
    api("androidx.compose.ui:ui")
    api("androidx.compose.material3:material3")
    api("androidx.compose.material:material-icons-extended")
    api("androidx.activity:activity-compose:1.10.1")
    api("androidx.lifecycle:lifecycle-runtime-compose:2.9.1")
    api("androidx.core:core-ktx:1.16.0")
    api("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    api("androidx.work:work-runtime-ktx:2.10.1")
    api("com.google.android.play:app-update-ktx:2.1.0")
}
