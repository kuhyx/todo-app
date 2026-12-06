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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Peak memory (measured 2026-12-06): `flutter build apk` runs the Dart compile
// (frontend_server, ~1.4 GiB) as gradle's compileFlutterBuild<V> task. Order it
// before every Kotlin/Java compile so it never overlaps a daemon heap those
// compiles have grown: the build's peak drops ~0.8 GiB. Order only, no new work.
subprojects {
    tasks.configureEach {
        if (name.startsWith("compile") && (name.endsWith("Kotlin") || name.endsWith("JavaWithJavac"))) {
            mustRunAfter(rootProject.project(":app").tasks.matching { it.name.startsWith("compileFlutterBuild") })
        }
    }
}
