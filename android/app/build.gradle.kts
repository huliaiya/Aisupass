import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.Action
import org.gradle.api.execution.TaskExecutionGraph

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名配置来自 android/key.properties（不入库）。
//
// 缺失时不再静默回退 debug 签名：那会产出一个带 debug 证书的「正式包」，
// 用户无法区分，也装不上已用正式证书发布的升级版本。
// 本地调试 release 构建请显式传 -PallowDebugSigning=true。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

// 仅用于本地 `flutter run --release`，CI 永远不传这个参数。
val allowDebugSigning = (project.findProperty("allowDebugSigning") as String?)
    ?.toBooleanStrictOrNull() ?: false

fun requireSigningProperty(name: String): String {
    val value = keystoreProperties.getProperty(name)?.trim().orEmpty()
    if (value.isEmpty()) {
        throw GradleException(
            "key.properties 缺少必填项 $name：发布构建必须使用正式签名。",
        )
    }
    return value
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
                keyAlias = requireSigningProperty("keyAlias")
                keyPassword = requireSigningProperty("keyPassword")
                // storeFile 相对 android/app/ 解析。
                storeFile = file(requireSigningProperty("storeFile"))
                storePassword = requireSigningProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            // 有 key.properties 就用正式签名；本地调试可显式放开。
            // 其余情况留 null（无签名），绝不再回退 debug 证书：
            // 真正的拦截在下方 taskGraph 校验里，配置期不能抛，
            // 否则连 `flutter build apk --debug` 都会在配置期炸掉。
            signingConfig = when {
                keystorePropertiesFile.exists() -> signingConfigs.getByName("release")
                allowDebugSigning -> signingConfigs.getByName("debug")
                else -> null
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

// 正式包必须用正式签名：只有当任务图里真的出现 Release 产出任务时才拦，
// 这样 `flutter build apk --debug` / `flutter test` 不受影响。
// 显式用 Action<TaskExecutionGraph>：whenReady 还有 Closure 重载，
// 不写类型时 Kotlin 会解析到 Closure<Any>，导致图对象推不出类型。
// 注意 Action 的 lambda 是接收者 lambda，图对象就是 this，不能写成 { graph -> }。
if (!keystorePropertiesFile.exists() && !allowDebugSigning) {
    project.gradle.taskGraph.whenReady(
        Action<TaskExecutionGraph> {
            val releaseTasks = allTasks
                .map { it.name }
                .filter { name ->
                    name.endsWith("Release", ignoreCase = true) &&
                        (
                            name.startsWith("assemble", ignoreCase = true) ||
                                name.startsWith("bundle", ignoreCase = true) ||
                                name.startsWith("package", ignoreCase = true) ||
                                name.startsWith("sign", ignoreCase = true)
                            )
                }
            if (releaseTasks.isNotEmpty()) {
                throw GradleException(
                    "未找到 android/key.properties，release 构建无法签名（已拒绝回退 debug 证书）。\n" +
                        "正式发布请提供 key.properties；本地调试请加 -PallowDebugSigning=true。\n" +
                        "触发任务: ${releaseTasks.joinToString(", ")}",
                )
            }
        },
    )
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
