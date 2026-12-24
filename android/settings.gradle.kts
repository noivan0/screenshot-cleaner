pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        // 원스토어 IAP SDK 공식 배포 저장소 (Maven Central 이관 병행 기간에도 유지)
        maven { url = uri("https://repo.onestore.net/repository/onestore-sdk-public") }
    }
}
rootProject.name = "Sievly"
include(":app")
