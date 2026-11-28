plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

/* versionCode stays above the old WebView app (1.<run>) so this installs over it with all settings kept */
val run = (System.getenv("VERSION") ?: "1").toIntOrNull() ?: 1
val site = (System.getenv("SITE_URL") ?: "https://spesmuz.github.io/uno-menu/").lowercase()

android {
    namespace = "uz.uno.airways"
    compileSdk = 35
    defaultConfig {
        applicationId = "uz.uno.airways"
        minSdk = 23
        targetSdk = 35
        versionCode = 2000 + run
        versionName = "2.$run"
        buildConfigField("String", "SITE_URL", "\"$site\"")
        buildConfigField("String", "SB_URL", "\"https://eaxavnixuqgwashplnhz.supabase.co\"")
        buildConfigField("String", "SB_KEY", "\"sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril\"")
    }
    signingConfigs {
        create("rel") {
            storeFile = file(System.getenv("KS_FILE") ?: "/tmp/build.jks")
            storePassword = "android"
            keyAlias = System.getenv("KS_ALIAS") ?: "uno"
            keyPassword = "android"
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.getByName("rel")
        }
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    sourceSets["main"].res.srcDirs("src/main/res", "../../res")
    lint { checkReleaseBuilds = false; abortOnError = false }
}

dependencies {
    val bom = platform("androidx.compose:compose-bom:2024.09.03")
    implementation(bom)
    implementation("androidx.activity:activity-compose:1.9.2")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.6")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.media3:media3-exoplayer:1.4.1")
    implementation("androidx.media3:media3-ui:1.4.1")
    implementation("androidx.media3:media3-database:1.4.1")
    implementation("io.coil-kt:coil-compose:2.7.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
