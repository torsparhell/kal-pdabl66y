pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        // React Native-biblioteket, laget av hjem-rn/android-bygg/bygg.sh
        maven { url = uri("../hjem-rn/artifacts/android/maven") }
        maven { url = uri("https://www.jitpack.io"); content { includeGroupByRegex("com\\.github.*") } }
    }
}
rootProject.name = "Hjem"
include(":app")
