plugins {
    id("com.android.library") version "8.12.2"
}

android {
    namespace = "com.orbita.infinita.platform"
    compileSdk = 36
    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    compileOnly("org.godotengine:godot:4.6.3.stable")
    implementation("com.google.android.gms:play-services-ads:25.5.0")
    implementation("com.google.android.ump:user-messaging-platform:4.0.0")
}

tasks.register<Copy>("installOrbitaPlugin") {
    dependsOn("assembleRelease")
    from(layout.buildDirectory.file("outputs/aar/orbita-platform-release.aar"))
    into("../../addons/orbita_platform")
    rename { "orbita-platform.aar" }
}
