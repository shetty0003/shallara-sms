import org.gradle.api.tasks.Delete
import org.gradle.api.file.Directory

// 1. Declare global plugin versions
plugins {
    kotlin("android") version "2.1.0" apply false
    id("com.google.gms.google-services") version "4.4.3" apply false
}

// 2. All repositories used across subprojects
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// 3. Set custom build directory for root project (e.g., two levels up)
val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.set(newBuildDir)

// 4. Apply custom build directory for each subproject
subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    layout.buildDirectory.set(newSubprojectBuildDir)

    // Ensure evaluation order
    evaluationDependsOn(":app")
}

// 5. Custom clean task to delete the new root build directory
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
