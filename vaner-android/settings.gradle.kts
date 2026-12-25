pluginManagement {
    repositories {
        google()
        // Googles speil av Maven Central først (15.12.2026): Maven Central svarer 429 «Too Many Requests» til delte
        // byggemaskiner som GitHubs, og det stoppet Elisabeths bygg flere ganger samme kveld. Speilet har samme filer.
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        // Googles speil av Maven Central først (15.12.2026): Maven Central svarer 429 «Too Many Requests» til delte
        // byggemaskiner som GitHubs, og det stoppet Elisabeths bygg flere ganger samme kveld. Speilet har samme filer.
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
    }
}
rootProject.name = "Vaner"
include(":app")
// Felles kode for Elisabeths apper: innlogging, Claude-chatten, varsler, tema, oppdatering og krasjrapporter (25.12.2026).
include(":felles")
project(":felles").projectDir = file("../elisabeth-felles")
