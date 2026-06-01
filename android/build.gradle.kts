allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")
}

// Inalis natin ang force Java logic dito dahil mas safe itong gawin sa app/build.gradle
// para hindi mag-conflict sa plugins na kailangan ng specific Java versions.

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
