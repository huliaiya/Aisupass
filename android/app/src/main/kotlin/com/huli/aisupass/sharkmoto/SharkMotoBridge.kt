package com.huli.aisupass.sharkmoto

import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.TimeUnit
import java.util.concurrent.Executors

/**
 * Shark-Moto 提权的原生桥接层。
 *
 * 执行链是 `runner ksud` 探测 → `runner run` 落地，工作目录固定为
 * `/data/local/tmp/yh-shark-moto`。字段拼接全部走单引号壳，避免管理器包名或路径把
 * 环境变量撑破；profile 的 9 个地址字段来自构造器的 hex 字符串，本身不含特殊字符。
 */
internal class SharkMotoBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL).apply {
        setMethodCallHandler(this@SharkMotoBridge)
    }

    private val appContext = context.applicationContext
    private val workDir = File(WORK_DIR)
    private val profileFile = File(appContext.cacheDir, PROFILE_CACHE_NAME)
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "shark-moto-run").apply { isDaemon = true }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                // boot 解包 + kallsyms 解析是重 CPU/IO，留在平台线程会直接 ANR。
                "buildProfile" -> executor.execute { buildProfile(call, result) }
                "run" -> executor.execute { run(call, result) }
                // status() 读命令与缓存文件，异常时必须回调，否则 Dart 侧永久 await。
                "status" -> executor.execute {
                    val outcome = runCatching { status() }
                        .getOrElse { mapOf(
                            "supported" to true,
                            "runners" to emptyList<String>(),
                            "cachedRelease" to "",
                            "currentRelease" to "",
                            "releaseMatched" to false,
                        ) }
                    post { result.success(outcome) }
                }
                else -> post { result.notImplemented() }
            }
        } catch (error: Throwable) {
            postCatching { result.error("sharkMoto", error.message ?: error.javaClass.simpleName, null) }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        executor.shutdownNow()
    }

    private fun buildProfile(call: MethodCall, result: MethodChannel.Result) {
        // 本函数跑在 executor 后台线程；Result 必须切回主线程回调。
        // onMethodCall 的 try 只包住 executor.execute，包不住这里的 lambda；
        // 所以整个函数体自己兜底，任何 Throwable 都必须回调一次 result。
        var replied = false
        fun fail(code: String, message: String) {
            // fail 会从 getOrElse 的 lambda 里被调；post 是异步的，但这里先置位再排队，
            // 外层 return 后排队动作仍会执行，且不会有第二条路径重复回调。
            if (replied) return
            replied = true
            val posted = postCatching { result.error(code, message, null) }
            // 主线程不可用（页面销毁/looper 退出）时直接回，不能无限挂住调用方。
            if (!posted) runCatching { result.error(code, message, null) }
        }
        fun ok(value: Map<String, Any>) {
            if (replied) return
            replied = true
            val posted = postCatching { result.success(value) }
            if (!posted) runCatching { result.success(value) }
        }

        try {
            val bootPath = call.argument<String>("bootPath")
            if (bootPath.isNullOrBlank()) {
                fail("badArgs", "bootPath is required")
                return
            }
            val boot = File(bootPath)
            if (!boot.isFile) {
                fail("badArgs", "boot image not found: $bootPath")
                return
            }
            val kernel = BootImage.extractKernel(boot.readBytes()).getOrElse { error ->
                fail("kallsymsUnreadable", error.message ?: error.javaClass.simpleName)
                return
            }
            // 版本号取 ro.build.display.id，拿不到时退回 Build.DISPLAY：两者都是设置页显示的串。
            val buildString = systemProperty("ro.build.display.id")
                .takeIf { it.isNotBlank() }
                ?: Build.DISPLAY.orEmpty()
            val built = SharkMotoProfileBuilder.build(
                kernel.bytes,
                Build.MANUFACTURER.orEmpty(),
                Build.MODEL.orEmpty(),
                buildString,
            )
            val profile = built.getOrElse { error ->
                val code = (error as? SharkMotoProfileException)?.code ?: "buildFailed"
                fail(code, error.message ?: error.javaClass.simpleName)
                return
            }
            profileFile.writeText(profile.toDocument())
            ok(profile.toJson())
        } catch (error: Throwable) {
            // 未预期的 IO/内存/解析异常以前会静默吞掉，Dart 侧永远等不到回调。
            fail("buildFailed", error.message ?: error.javaClass.simpleName)
        }
    }

    private fun status(): Map<String, Any?> {
        val currentRelease = readCommand("uname -r").output.trim()
        val profileRelease = readCachedProfile()?.release.orEmpty()
        val matched = profileRelease.isNotEmpty() && profileRelease == currentRelease
        return mapOf(
            "supported" to true,
            "runners" to RUNNERS.keys.toList().sorted(),
            "cachedRelease" to profileRelease,
            "currentRelease" to currentRelease,
            "releaseMatched" to matched,
        )
    }

    private fun run(call: MethodCall, result: MethodChannel.Result) {
        val managerPackage = call.argument<String>("managerPackage")
        val ksudPath = call.argument<String>("ksudPath")
        val kernelRelease = call.argument<String>("kernelRelease")
        if (
            managerPackage.isNullOrBlank() || ksudPath.isNullOrBlank() ||
            kernelRelease.isNullOrBlank()
        ) {
            post {
                result.error(
                    "badArgs",
                    "managerPackage, ksudPath and kernelRelease are required",
                    null,
                )
            }
            return
        }
        val profile = readCachedProfile()
        if (profile == null) {
            post { result.error("noProfile", "没有缓存的 profile，请先 buildProfile", null) }
            return
        }
        if (profile.release.trim() != kernelRelease.trim()) {
            post {
                result.error(
                    "releaseMismatch",
                    "profile release 与 kernelRelease 不一致：${profile.release} / $kernelRelease",
                    null,
                )
            }
            return
        }
        try {
            val runner = RUNNERS[profile.engine] ?: RUNNERS.getValue("CVE61")
            prepareWorkDir(profile.engine, runner)
            val exports = exports(profile, managerPackage, ksudPath, kernelRelease)
            val probe = shell("cd $QUOTE$WORK_DIR$QUOTE && $exports && ./$runner ksud", PROBE_TIMEOUT_MS)
            if (probe.exitCode != 0) {
                post {
                    result.success(
                        runResult(false, probe.exitCode, probe.output, "runner ksud 探测失败"),
                    )
                }
                return
            }
            val probed = parseProbe(probe.output)
            if (probed == null) {
                post {
                    result.success(
                        runResult(false, probe.exitCode, probe.output, "探测输出缺少 KSUD=/SOURCE="),
                    )
                }
                return
            }
            if (probed.ksud != ksudPath.trim()) {
                post {
                    result.success(
                        runResult(
                            false,
                            probe.exitCode,
                            probe.output,
                            "探测到的 ksud 与传入不一致：${probed.ksud} / $ksudPath",
                        ),
                    )
                }
                return
            }
            val execution = shell(
                "cd $QUOTE$WORK_DIR$QUOTE && $exports && ./$runner run",
                RUN_TIMEOUT_MS,
            )
            post {
                result.success(
                    runResult(
                        execution.exitCode == 0,
                        execution.exitCode,
                        execution.output,
                        if (execution.exitCode == 0) "" else "runner run 执行失败",
                    ),
                )
            }
        } catch (error: Throwable) {
            post {
                result.success(
                    runResult(false, -1, "", error.message ?: error.javaClass.simpleName),
                )
            }
        }
    }

    private fun prepareWorkDir(engine: String, runner: String) {
        val reset = shell("rm -rf $QUOTE$WORK_DIR$QUOTE && mkdir -p $QUOTE$WORK_DIR$QUOTE", 10_000L)
        if (reset.exitCode != 0) {
            throw IllegalStateException("准备工作目录失败：${reset.output}")
        }
        val runnerBytes = readAsset("escalation/shark_moto/runners/$runner")
            ?: throw IllegalStateException("runner 资源缺失：$runner")
        if (runnerBytes.isEmpty()) throw IllegalStateException("runner 资源为空：$runner")
        writeRemote(File(workDir, runner), runnerBytes, executable = true)

        val safetyBytes = readAsset("escalation/vivo_wired/yh_safety.sh")
            ?: throw IllegalStateException("yh_safety.sh 资源缺失")
        writeRemote(File(workDir, "yh_safety.sh"), safetyBytes, executable = true)

        // ko 只对 CVE61 引擎有意义：其它引擎的 vermagic 不同，推上去也是废料。
        if (engine == "CVE61") {
            val koBytes = readAsset("escalation/shark_moto/android14-6.1_kernelsu.ko")
                ?: throw IllegalStateException("内核模块资源缺失")
            if (koBytes.isEmpty()) throw IllegalStateException("内核模块资源为空")
            val koName = "android14-6.1_kernelsu.ko"
            writeRemote(File(workDir, koName), koBytes, executable = false)
            writeRemote(File(workDir, "ko.bin"), koBytes, executable = false)
        }
    }

    private fun exports(
        profile: SharkMotoProfile,
        managerPackage: String,
        ksudPath: String,
        kernelRelease: String,
    ): String {
        val kmi = kmiOf(kernelRelease)
        val gate = gateOf(profile.engine, kernelRelease)
        val assignments = linkedMapOf(
            "PATH" to "/system/bin:/system/xbin:/data/adb/ksu/bin",
            "HOME" to "/",
            "PYB110_DIR" to WORK_DIR,
            "PYB110_KMI" to kmi,
            "PYB110_MANAGER" to "kernelsu",
            "PYB110_MANAGER_PKG" to managerPackage.trim(),
            "PYB110_KSUD" to ksudPath.trim(),
            "PYB110_CHASE" to "1",
            "PYB110_FILES_DIR" to WORK_DIR,
            "PYB110_GATE" to gate,
            "PYB110_YH_SAFETY" to "$WORK_DIR/yh_safety.sh",
            "PYB110_YH_SAFE_FLAG" to "1",
            "PYB110_YH_STOP_RISKDETECT" to "0",
            "PYB110_YH_RMMOD_GUARD" to "1",
            "PYB110_DYNAMIC_PROFILE" to "1",
            "PYB110_TIMER_SITE" to profile.timerSite,
            "PYB110_TIMER_LOW21" to profile.timerLow21,
            "PYB110_COPY_LOW21" to profile.copyLow21,
            "PYB110_SELINUX_STATE" to profile.selinuxState,
            "PYB110_PANIC_ON_WARN" to profile.panicOnWarn,
            "PYB110_ROOT_USER" to profile.rootUser,
            "PYB110_INIT_USER_NS" to profile.initUserNs,
            "PYB110_INIT_UCOUNTS" to profile.initUcounts,
            "PYB110_INIT_GROUPS" to profile.initGroups,
            "PYB110_SITE_MASK" to profile.siteMask,
        )
        return assignments.entries.joinToString(" && ") { (key, value) ->
            "export $key=$QUOTE${escape(value)}$QUOTE"
        }
    }

    private fun kmiOf(kernelRelease: String): String {
        val match = KMI_PATTERN.matchEntire(kernelRelease.trim())
            ?: throw IllegalArgumentException("kernelRelease 格式不对：$kernelRelease")
        return "android${match.groupValues[2]}-${match.groupValues[1]}"
    }

    private fun gateOf(engine: String, kernelRelease: String): String {
        val release = kernelRelease.lowercase()
        val abogki = release.contains("abogki")
        if (engine == "CVE66127" && abogki) return "0"
        if (release.contains("6.18.21") && abogki) return "0"
        if (engine == "CVE61258" &&
            (release.contains("gdd6fd5c98918") || release.contains("g690108013dcc"))
        ) {
            return "0"
        }
        return "1"
    }

    private fun parseProbe(output: String): Probed? {
        val ksud = output.lineSequence().firstNotNullOfOrNull { line ->
            line.trim().takeIf { it.startsWith("KSUD=") }?.removePrefix("KSUD=")?.trim()
        } ?: return null
        val source = output.lineSequence().firstNotNullOfOrNull { line ->
            line.trim().takeIf { it.startsWith("SOURCE=") }?.removePrefix("SOURCE=")?.trim()
        } ?: return null
        return Probed(ksud, source)
    }

    private fun systemProperty(key: String): String = try {
        val clazz = Class.forName("android.os.SystemProperties")
        val get = clazz.getMethod("get", String::class.java)
        (get.invoke(null, key) as? String).orEmpty()
    } catch (_: Exception) {
        ""
    }

    private fun readAsset(path: String): ByteArray? = try {
        appContext.assets.open(path).use { input -> input.readBytes() }
    } catch (_: Exception) {
        null
    }

    private fun writeRemote(target: File, bytes: ByteArray, executable: Boolean) {
        val encoded = android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP)
        val mode = if (executable) "0755" else "0644"
        val command = "printf %s $QUOTE$encoded$QUOTE | base64 -d > $QUOTE${target.path}$QUOTE && " +
            "chmod $mode $QUOTE${target.path}$QUOTE"
        val written = shell(command, 30_000L)
        if (written.exitCode != 0) {
            throw IllegalStateException("推送 ${target.name} 失败：${written.output}")
        }
    }

    private fun readCachedProfile(): SharkMotoProfile? {
        if (!profileFile.isFile) return null
        val document = runCatching { profileFile.readText() }.getOrNull() ?: return null
        val release = extractJsonField(document, "release") ?: return null
        val model = extractJsonField(document, "model").orEmpty()
        val engine = extractJsonField(document, "engine").orEmpty()
        return SharkMotoProfile(
            release = release,
            model = model,
            engine = engine,
            timerSite = extractJsonField(document, "timer_site").orEmpty(),
            timerLow21 = extractJsonField(document, "timer_low21").orEmpty(),
            copyLow21 = extractJsonField(document, "copy_low21").orEmpty(),
            selinuxState = extractJsonField(document, "selinux_state").orEmpty(),
            panicOnWarn = extractJsonField(document, "panic_on_warn").orEmpty(),
            rootUser = extractJsonField(document, "root_user").orEmpty(),
            initUserNs = extractJsonField(document, "init_user_ns").orEmpty(),
            initUcounts = extractJsonField(document, "init_ucounts").orEmpty(),
            initGroups = extractJsonField(document, "init_groups").orEmpty(),
            siteMask = extractJsonField(document, "site_mask").orEmpty(),
        )
    }

    private fun extractJsonField(document: String, key: String): String? {
        val marker = "\"$key\":\""
        val start = document.indexOf(marker)
        if (start < 0) return null
        val valueStart = start + marker.length
        val end = document.indexOf('"', valueStart)
        if (end < 0) return null
        return document.substring(valueStart, end)
    }

    private fun shell(command: String, timeoutMs: Long): ShellOutcome {
        val process = ProcessBuilder("/system/bin/sh", "-c", command)
            .redirectErrorStream(true)
            .start()
        val stdout = ByteArrayOutputStream()
        val reader = Thread({
            val buffer = ByteArray(16 * 1024)
            while (true) {
                val count = try {
                    process.inputStream.read(buffer)
                } catch (_: Exception) {
                    -1
                }
                if (count <= 0) break
                stdout.write(buffer, 0, count)
            }
        }, "shark-moto-output").apply { isDaemon = true }
        reader.start()
        val finished = process.waitFor(timeoutMs, TimeUnit.MILLISECONDS)
        if (!finished) {
            process.destroyForcibly()
            reader.join(2_000L)
            return ShellOutcome(-1, stdout.toString(Charsets.UTF_8) + "\n[timeout]")
        }
        reader.join(2_000L)
        return ShellOutcome(process.exitValue(), stdout.toString(Charsets.UTF_8))
    }

    private fun readCommand(command: String): ShellOutcome = try {
        shell(command, 5_000L)
    } catch (_: Exception) {
        ShellOutcome(-1, "")
    }

    private fun runResult(
        success: Boolean,
        exitCode: Int,
        output: String,
        error: String,
    ): Map<String, Any?> = mapOf(
        "success" to success,
        "exitCode" to exitCode,
        "output" to output,
        "error" to error,
    )

    private fun escape(value: String): String = value.replace("'", "'\\''")

    private fun postCatching(action: () -> Unit): Boolean = try {
        android.os.Handler(android.os.Looper.getMainLooper()).post(action)
    } catch (_: Throwable) {
        false
    }

    private fun post(action: () -> Unit) {
        postCatching(action)
    }

    private data class Probed(val ksud: String, val source: String)

    private data class ShellOutcome(val exitCode: Int, val output: String)

    private companion object {
        const val CHANNEL = "aisupass/shark_moto"
        const val WORK_DIR = "/data/local/tmp/yh-shark-moto"
        const val PROFILE_CACHE_NAME = "shark_moto_current_profile.json"
        const val QUOTE = "\'"
        const val PROBE_TIMEOUT_MS = 30_000L
        const val RUN_TIMEOUT_MS = 180_000L
        val KMI_PATTERN = Regex("""(\d+\.\d+)\.\d+-android(\d+)""")
        val RUNNERS = mapOf(
            "CVE61" to "libk61",
            "CVE66118" to "libk66118",
            "CVE66127" to "libk66127",
            "CVE61269" to "libk61269",
            "CVE61258" to "libk61258",
            "CVE61238" to "libk61238",
            "CVE61230" to "libk61230",
            "CVE61223" to "libk61223",
            "CVE61821" to "libk61821",
        )
    }
}
