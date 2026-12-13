plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

/* versionCode stays above the old WebView app (1.<run>) so this installs over it with all settings kept */
val run = (System.getenv("VERSION") ?: "1").toIntOrNull() ?: 1
val site = (System.getenv("SITE_URL") ?: "https://spesmuz.github.io/uno-menu/").lowercase()
val appId = System.getenv("APP_ID")?.takeIf { it.isNotBlank() } ?: "uz.uno.airways"
/* the APK from GitHub (not the Play Market build) updates itself: it alone gets the install permission */
val sideload = System.getenv("APP_ID").isNullOrBlank() && gradle.startParameter.taskNames.none { it.contains("bundle", ignoreCase = true) }

/* Firebase push: values from app/google-services.json (not a secret). No file → push stays on the 15-minute check only. */
val fcm: Map<String, String> = run {
    val f = file("google-services.json")
    if (!f.exists()) return@run emptyMap()
    @Suppress("UNCHECKED_CAST")
    val j = groovy.json.JsonSlurper().parse(f) as Map<String, Any?>
    val info = j["project_info"] as Map<String, Any?>
    val clients = (j["client"] as List<Map<String, Any?>>)
    val c = clients.firstOrNull { ((it["client_info"] as Map<String, Any?>)["android_client_info"] as Map<String, Any?>)["package_name"] == appId }
        ?: return@run emptyMap()
    mapOf(
        "APP" to ((c["client_info"] as Map<String, Any?>)["mobilesdk_app_id"] as String),
        "KEY" to (((c["api_key"] as List<Map<String, Any?>>).first())["current_key"] as String),
        "PROJECT" to (info["project_id"] as String),
        "SENDER" to (info["project_number"] as String),
    )
}

android {
    namespace = "uz.uno.airways"
    compileSdk = 35
    defaultConfig {
        // Play Market build uses its own id (uz.uno.airways is taken on Google Play); the sideloaded APK keeps uz.uno.airways
        applicationId = appId
        minSdk = 23
        targetSdk = 35
        versionCode = 2000 + run
        versionName = "2.$run"
        buildConfigField("String", "SITE_URL", "\"$site\"")
        buildConfigField("boolean", "SIDELOAD", sideload.toString())
        buildConfigField("String", "SB_URL", "\"https://eaxavnixuqgwashplnhz.supabase.co\"")
        buildConfigField("String", "SB_KEY", "\"sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril\"")
        buildConfigField("String", "FCM_APP", "\"${fcm["APP"] ?: ""}\"")
        buildConfigField("String", "FCM_KEY", "\"${fcm["KEY"] ?: ""}\"")
        buildConfigField("String", "FCM_PROJECT", "\"${fcm["PROJECT"] ?: ""}\"")
        buildConfigField("String", "FCM_SENDER", "\"${fcm["SENDER"] ?: ""}\"")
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
    if (sideload) sourceSets["release"].manifest.srcFile("src/sideload/AndroidManifest.xml")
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
    implementation("com.google.firebase:firebase-messaging:24.0.3")
}
