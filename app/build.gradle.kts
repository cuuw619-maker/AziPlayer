import com.google.gms.googleservices.GoogleServicesPlugin.MissingGoogleServicesStrategy
import groovy.json.JsonSlurper
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.tasks.InputFile
import org.gradle.api.tasks.OutputFile
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction

plugins {
  alias(libs.plugins.android.application)
  alias(libs.plugins.google.devtools.ksp)
  alias(libs.plugins.secrets)
  alias(libs.plugins.google.services)
}

android {
  namespace = "com.example"
  compileSdk { version = release(36) { minorApiLevel = 1 } }

  defaultConfig {
    applicationId = "com.azi.player"
    minSdk = 24
    targetSdk = 36
    versionCode = 2
    versionName = "0.0.2 beta"

    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    ndk {
      abiFilters += listOf("arm64-v8a", "armeabi-v7a")
    }
  }

  // Do not remove or modify these signingConfigs. They are necessary for building, installing,
  // and updating Android apps in AI Studio.
  signingConfigs {
    create("release") {
      val keystorePath = System.getenv("KEYSTORE_PATH") ?: "${rootDir}/my-upload-key.jks"
      storeFile = file(keystorePath)
      storePassword = System.getenv("STORE_PASSWORD")
      keyAlias = "upload"
      keyPassword = System.getenv("KEY_PASSWORD")
    }
    create("debugConfig") {
      storeFile = file("${rootDir}/debug.keystore")
      storePassword = "android"
      keyAlias = "androiddebugkey"
      keyPassword = "android"
    }
  }

  buildTypes {
    release {
      isCrunchPngs = false
      isMinifyEnabled = false
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
      // Do not remove or modify this signingConfig assignment. It is necessary for Android apps in
      // AI Studio.
      signingConfig = signingConfigs.getByName("release")
    }
    debug {
      // Do not remove or modify this signingConfig assignment. It is necessary for Android apps in
      // AI Studio.
      signingConfig = signingConfigs.getByName("debugConfig")
    }
  }
  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
  }
  buildFeatures {
    buildConfig = true
  }
  testOptions { unitTests { isIncludeAndroidResources = true } }
  dependenciesInfo {
    includeInApk = false
    includeInBundle = true
  }
}

// Configure the Secrets Gradle Plugin to use .env and .env.example files
// to match the convention used in Web projects.
secrets {
  propertiesFileName = ".env"
  defaultPropertiesFileName = ".env.example"
  ignoreList.add("FIREBASE_APPCHECK_DEBUG_TOKEN")
}

googleServices { missingGoogleServicesStrategy = MissingGoogleServicesStrategy.ERROR }

abstract class SyncFirebaseJsonTask : DefaultTask() {
  @get:InputFile
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val sourceJsonFile: RegularFileProperty

  @get:OutputFile
  abstract val targetGoogleServicesFile: RegularFileProperty

  @TaskAction
  fun syncAndValidate() {
    val src = sourceJsonFile.get().asFile
    if (!src.exists() || !src.isFile || src.length() == 0L) {
      throw GradleException(
        "Firebase configuration file is missing or empty: ${src.absolutePath}. " +
          "Place your valid Firebase JSON into app/json/json.json."
      )
    }
    val parsed = try {
      JsonSlurper().parse(src)
    } catch (e: Exception) {
      throw GradleException(
        "Firebase configuration in app/json/json.json is invalid JSON: ${e.message}",
        e
      )
    }
    val root = parsed as? Map<*, *>
      ?: throw GradleException("Firebase configuration in app/json/json.json must be a JSON object.")
    val projectInfo = root["project_info"] as? Map<*, *>
    val projectId = projectInfo?.get("project_id")?.toString()?.trim().orEmpty()
    if (projectId.isEmpty()) {
      throw GradleException(
        "Firebase configuration in app/json/json.json is missing 'project_info.project_id'."
      )
    }
    val clients = root["client"] as? List<*>
    if (clients.isNullOrEmpty()) {
      throw GradleException(
        "Firebase configuration in app/json/json.json must contain a non-empty 'client' array."
      )
    }
    val matchingClient = clients.filterIsInstance<Map<*, *>>().firstOrNull { client ->
      val clientInfo = client["client_info"] as? Map<*, *>
      val androidInfo = clientInfo?.get("android_client_info") as? Map<*, *>
      androidInfo?.get("package_name")?.toString()?.trim() == "com.azi.player"
    } ?: throw GradleException(
      "Firebase configuration in app/json/json.json does not contain an Android client for package 'com.azi.player'."
    )
    val apiKeys = matchingClient["api_key"] as? List<*>
    val hasApiKey = apiKeys?.filterIsInstance<Map<*, *>>()
      ?.any { !it["current_key"]?.toString()?.trim().isNullOrEmpty() } == true
    if (!hasApiKey) {
      throw GradleException(
        "Firebase configuration in app/json/json.json for 'com.azi.player' is missing 'api_key[0].current_key'."
      )
    }

    val dst = targetGoogleServicesFile.get().asFile
    dst.parentFile?.mkdirs()
    val srcBytes = src.readBytes()
    if (!dst.exists() || !dst.readBytes().contentEquals(srcBytes)) {
      dst.writeBytes(srcBytes)
    }
    logger.lifecycle(
      "Firebase config verified and loaded from app/json/json.json (project_id=$projectId)."
    )
  }
}

val syncFirebaseJsonConfig = tasks.register<SyncFirebaseJsonTask>("syncFirebaseJsonConfig") {
  group = "firebase"
  description = "Validates app/json/json.json and syncs it to app/google-services.json for Google Services."
  sourceJsonFile.set(layout.projectDirectory.file("json/json.json"))
  targetGoogleServicesFile.set(layout.projectDirectory.file("google-services.json"))
}

tasks.matching { it.name.startsWith("process") && it.name.endsWith("GoogleServices") }.configureEach {
  dependsOn(syncFirebaseJsonConfig)
}

tasks.named("preBuild") {
  dependsOn(syncFirebaseJsonConfig)
}

// Some unused dependencies are commented out below instead of being removed.
// This makes it easy to add them back in the future if needed.
dependencies {
  implementation(platform(libs.firebase.bom))
  debugImplementation("com.azi.flutter_module:flutter_debug:1.0")
  releaseImplementation("com.azi.flutter_module:flutter_release:1.0")
  implementation(libs.androidx.core.ktx)
  implementation(libs.androidx.lifecycle.runtime.ktx)
  implementation(libs.androidx.media3.exoplayer)
  implementation(libs.androidx.media3.session)
  implementation(libs.androidx.media3.transformer)
  implementation(libs.androidx.media3.effect)
  implementation(libs.androidx.media3.common)
  implementation(libs.firebase.firestore)
  implementation(libs.firebase.auth)
  implementation(libs.androidx.credentials)
  implementation(libs.androidx.credentials.play.services)
  implementation(libs.googleid)
  implementation(libs.kotlinx.coroutines.android)
  implementation(libs.kotlinx.coroutines.core)
  testImplementation(libs.androidx.core)
  testImplementation(libs.androidx.junit)
  testImplementation(libs.junit)
  testImplementation(libs.kotlinx.coroutines.test)
  testImplementation(libs.robolectric)
  androidTestImplementation(libs.androidx.espresso.core)
  androidTestImplementation(libs.androidx.junit)
  androidTestImplementation(libs.androidx.runner)
}
