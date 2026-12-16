import com.android.build.api.variant.LibraryAndroidComponentsExtension

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

subprojects {
    plugins.withId("com.android.library") {
        // Published wakelock_plus assumes AGP 9 supplies Kotlin. This project
        // still sets android.builtInKotlin=false, so keep its Kotlin plugin enabled.
        if (name == "wakelock_plus" && !pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
        extensions.configure<LibraryAndroidComponentsExtension> {
            finalizeDsl { extension ->
                // Plugin modules can lag the app's Android tools even when
                // their dependencies already require current APIs.
                extension.compileSdk = 36
                extension.buildToolsVersion = "36.1.0"
                // The Flutter plugin copies the app's build types into every plugin
                // module, so `minified` arrives here carrying the app's shrinker flags.
                // Library-level shrinking then deletes the plugin entry points that only
                // GeneratedPluginRegistrant references, and the app's R8 fails on the
                // missing classes. Only the app should shrink.
                extension.buildTypes.findByName("minified")?.isMinifyEnabled = false
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
