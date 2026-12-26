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
    if (project.name == "android_file_picker") {
        project.evaluationDependsOn(":app")
        project.beforeEvaluate {
            val appFlutter = rootProject.project(":app").extensions.findByName("flutter")
            if (appFlutter != null && project.extensions.findByName("flutter") == null) {
                project.extensions.add("flutter", appFlutter)
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
