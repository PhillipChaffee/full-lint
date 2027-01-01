
buildscript {
    configurations.classpath {
        resolutionStrategy.activateDependencyLocking()
        resolutionStrategy.eachDependency {
            when (requested.group to requested.name) {
                "com.google.guava" to "guava" -> useVersion("33.7.2-jre")
                "org.apache.commons" to "commons-lang3" -> useVersion("3.18.0")
                "org.bitbucket.b_c" to "jose4j" -> useVersion("0.9.6")
                "org.jdom" to "jdom2" -> useVersion("2.0.6.1")
            }
            if (requested.group == "org.bouncycastle" && requested.name.endsWith("-jdk18on")) {
                useVersion("1.85")
            }
            // An example value: the project owns its Kotlin version.
            if (requested.group == "org.jetbrains.kotlin" && requested.name == "kotlin-gradle-plugin") {
                useVersion("2.4.21")
            }
        }
    }
}
plugins {
    id("com.autonomousapps.dependency-analysis") version "3.21.0"
    id("com.android.library") version "9.5.3"
}

android {
    lint {
        abortOnError = true
        warningsAsErrors = true
    }
    namespace = "org.example.coverage"
    compileSdk = 37
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        minSdk = 26
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildTypes {
        debug {
            enableAndroidTestCoverage = true
        }
    }
    testCoverage {
        jacocoVersion = "0.8.16"
    }
}
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}
dependencies {
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestRuntimeOnly("androidx.test:runner:1.7.0")
    androidTestImplementation("junit:junit:4.13.2")
}

dependencyLocking {
    lockAllConfigurations()
    lockMode.set(LockMode.STRICT)
}

// Fix vendor transitive versions in build, lint and instrumentation configurations.
configurations.configureEach {
    resolutionStrategy.eachDependency {
        when (requested.group to requested.name) {
            "com.google.guava" to "guava" -> useVersion("33.7.2-jre")
            "org.apache.commons" to "commons-lang3" -> useVersion("3.18.0")
            "org.apache.httpcomponents" to "httpclient" -> useVersion("4.5.14")
        }
        if (requested.group == "org.bouncycastle" && requested.name.endsWith("-jdk18on")) {
            useVersion("1.85")
        }
    }
}

dependencyAnalysis {
    issues {
        all {
            onAny {
                severity("fail")
            }
        }
    }
}
