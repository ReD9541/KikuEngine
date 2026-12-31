plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.plugin.compose")
}
group = "com.personal.kiku" // An app asks for com.personal.kiku:tv
android {
    namespace = "com.personal.kiku.tv"
    compileSdk = 35
    defaultConfig { minSdk = 26 }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true }
}
dependencies {
    api(project(":engine"))
    api("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("io.coil-kt:coil-compose:2.6.0")
}
