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
        // Bare BlurView (expo-blur) hentes herfra, så ingen andre kan få inn en pakke den veien
        maven { url = uri("https://www.jitpack.io"); content { includeGroup("com.github.Dimezis") } }
    }
}
rootProject.name = "Hjem"
include(":app")
