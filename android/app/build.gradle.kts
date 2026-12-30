plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "ch.pvcomp.novaswarm"
    compileSdk = 36
    defaultConfig {
        applicationId = "ch.pvcomp.novaswarm"
        minSdk = 29
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
    }
    buildTypes {
        release {
            // Für die direkte Installation mit dem lokalen Debug-Schlüssel signiert.
            // Für den Play Store braucht es einen eigenen Schlüssel.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    testOptions.unitTests {
        isIncludeAndroidResources = true
        all {
            it.maxHeapSize = "3g"
            it.systemProperty("shots", layout.buildDirectory.dir("shots").get().asFile.path)
        }
    }
}

kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

dependencies {
    implementation("androidx.window:window-java:1.5.1")
    implementation("androidx.core:core:1.16.0") // liefert nur den Consumer-Typ für window-java
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16.1")
    testImplementation("androidx.test:core:1.7.0")
    testImplementation("androidx.window:window-testing:1.5.1")
}
