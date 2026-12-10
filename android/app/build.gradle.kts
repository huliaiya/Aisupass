import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名配置来自 android/key.properties（不入库），缺失时回退 debug 签名。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

android {
    namespace = "com.huli.aisupass"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.huli.aisupass"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 无线调试配对与 mDNS 发现需要 Android 11+（API 30）。
        minSdk = 30
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 只打 64 位产物。Flutter 插件已在 apply 阶段写入默认 ABI 列表，
        // 必须先 clear 再设置，否则 armv7/x86_64 会残留并触发仅支持 ARM64 的汇编。
        ndk {
            abiFilters.clear()
            abiFilters.add("arm64-v8a")
        }
    }

    packaging {
        jniLibs {
            // 保留目录内 .so 原始字节，不压缩、不 strip。
            useLegacyPackaging = true
            keepDebugSymbols += "**/*.so"
        }
    }

    externalNativeBuild {
        cmake {
            path("src/main/jni/CMakeLists.txt")
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                // storeFile 相对 android/app/ 解析。
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // 无 key.properties 时（如 CI）沿用 debug 签名，保证 flutter run --release 可用。
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }

            // 注意：当前未开启 minify（libadb 的 AAR 没有 consumer-rules），
            // 规则先挂在这里，开启 minify 前需要补齐依赖侧的 keep。
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // shell 通道（L1）唯一来源：应用内完成 ADB 无线调试配对，无需装任何外部 App。
    // - libadb-android：SPAKE2 配对 + TLS 连接 + ADB 协议 + shell 流，全在库内；
    // - sun-security-android：生成配对/连接共用的自签 X509 证书（包名已 repackage 为
    //   android.sun.security.x509.*，不是 JDK 的 sun.security.x509.*）；
    // - conscrypt-android：TLS 1.3 provider，libadb 的 SslUtils 会优先查找它。
    // 三者只在 JitPack 发布，仓库配置见 settings.gradle.kts / build.gradle.kts。
    implementation("com.github.MuntashirAkon:libadb-android:3.1.1")
    implementation("com.github.MuntashirAkon:sun-security-android:1.1")
    implementation("org.conscrypt:conscrypt-android:2.5.3")

    // OTA payload 解包：payload.bin 的 REPLACE_BZ 操作是 bzip2 压缩，
    // 只用其中的 BZip2CompressorInputStream，避免自行实现 bzip2 解码器。
    implementation("org.apache.commons:commons-compress:1.27.1")
    // REPLACE_XZ 操作改用官方 XZ for Java 解码，替换自研 LZMA2 解码器。
    implementation("org.tukaani:xz:1.10")
}
