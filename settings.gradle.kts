pluginManagement {
  repositories {
    google {
      content {
        includeGroupByRegex("com\\.android.*")
        includeGroupByRegex("com\\.google.*")
        includeGroupByRegex("androidx.*")
      }
    }
    mavenCentral()
    gradlePluginPortal()
  }
}

plugins { id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0" }

dependencyResolutionManagement {
  repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
  repositories {
    google()
    mavenCentral()
    maven { url = uri("https://storage.googleapis.com/download.flutter.io") }
    val flutterAarRepo = java.io.File(settingsDir, "flutter_module/build/host/outputs/repo")
    if (flutterAarRepo.exists()) {
      maven { url = flutterAarRepo.toURI() }
    }
  }
}

rootProject.name = "Azi Player"

include(":app")
