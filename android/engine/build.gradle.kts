plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.plugin.compose")
}
group = "com.personal.kiku" // An app asks for com.personal.kiku:engine
version = Regex("version = \"(.+)\"").find(file("../../ios/Sources/Version.swift").readText())!!.groupValues[1]
android {
    // The classes stay in com.personal.kiku: installed apps know the playback service by that name.
    namespace = "com.personal.kiku.engine"
    compileSdk = 35
    defaultConfig { minSdk = 26; buildConfigField("String", "VERSION", "\"$version\"") }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true; buildConfig = true }
}
dependencies {
    api(platform("androidx.compose:compose-bom:2024.12.01"))
    api("androidx.compose.runtime:runtime")
    val media3 = "1.5.1"
    api("androidx.media3:media3-exoplayer:$media3")
    api("androidx.media3:media3-exoplayer-hls:$media3")
    api("androidx.media3:media3-session:$media3")
    api("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("io.coil-kt:coil:2.6.0")
    api("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.0")
    testImplementation("junit:junit:4.13.2")
}
