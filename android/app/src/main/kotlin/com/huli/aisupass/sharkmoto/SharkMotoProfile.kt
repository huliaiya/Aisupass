package com.huli.aisupass.sharkmoto

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Shark-Moto 的型号 profile。
 *
 * 上游把加载内核模块前需要的一切固化进这份 profile：几个内核符号的地址、两个
 * 调用点的低 21 位、以及一组开关。字段全部以十六进制字符串保存，与上游 JSON
 * 的写法一致，避免 Dart 侧再处理一次数值格式。
 */
internal data class SharkMotoProfile(
    /** 内核完整版本串，`uname -r` 的等值。 */
    val release: String,
    /** 机型标识，`厂商 型号 (内核 build 串)`。 */
    val model: String,
    /** 引擎标签；上游用它区分不同 CVE 的实现。 */
    val engine: String,
    /** 定时器站点地址。 */
    val timerSite: String,
    /** 定时器站点低 21 位。 */
    val timerLow21: String,
    /** 任务结构拷贝站点低 21 位。 */
    val copyLow21: String,
    /** `selinux_state` 符号地址。 */
    val selinuxState: String,
    /** `panic_on_warn` 符号地址；缺失时为 `0x0`。 */
    val panicOnWarn: String,
    /** `root_user` 符号地址；缺失时为 `0x0`。 */
    val rootUser: String,
    /** `init_user_ns` 符号地址。 */
    val initUserNs: String,
    /** `init_ucounts` 符号地址；缺失时为 `0x0`。 */
    val initUcounts: String,
    /** `init_groups` 符号地址；缺失时为 `0x0`。 */
    val initGroups: String,
    /** 站点掩码，上游写死 `0xffff`。 */
    val siteMask: String,
) {
    /** 序列化成上游那份 `shark_moto_profiles.json` 里的单条结构。 */
    fun toJson(): Map<String, Any> = mapOf(
        "release" to release,
        "model" to model,
        "engine" to engine,
        "timer_site" to timerSite,
        "timer_low21" to timerLow21,
        "copy_low21" to copyLow21,
        "selinux_state" to selinuxState,
        "panic_on_warn" to panicOnWarn,
        "root_user" to rootUser,
        "init_user_ns" to initUserNs,
        "init_ucounts" to initUcounts,
        "init_groups" to initGroups,
        "site_mask" to siteMask,
    )

    /** 写进 profile 文件的完整文档。 */
    fun toDocument(): String {
        val entry = toJson()
            .entries
            .joinToString(",") { (key, value) -> "\"$key\":\"$value\"" }
        return "{\"version\":1,\"profiles\":[{$entry}]}"
    }
}

/**
 * 从内核镜像重建 Shark-Moto profile。
 *
 * 13 个字段里，`release` / `model` / `engine` / `siteMask` 不需要内核数据；
 * 剩下 9 个要么是 kallsyms 里的符号地址，要么是内核代码里某个调用点的低 21 位。
 * 因此本类分两步：先重建 kallsyms，再按符号与调用点算字段。
 */
internal object SharkMotoProfileBuilder {

    /** 压缩 kallsyms 的 token 表首字母序；上游用的同一个常量。 */
    private const val TOKEN_CHARS = "0123456789_abcdefghijklmnopqrstuvwxyzT"

    /** 必需符号：缺一个就无法构造 profile。 */
    private val REQUIRED_SYMBOLS = listOf("selinux_state", "init_user_ns")

    /** 可选符号：缺失时写 `0x0`，模块侧会在运行期自己再解析。 */
    private val OPTIONAL_SYMBOLS = listOf(
        "panic_on_warn",
        "root_user",
        "init_ucounts",
        "init_groups",
    )

    /** 定时器站点的锚点函数名。 */
    private val TIMER_ANCHORS = listOf("alloc_posix_timer", "do_timer_create")

    /** 任务结构拷贝站点的锚点函数名。 */
    private val COPY_ANCHORS = listOf("alloc_task_struct_node", "copy_process", "dup_task_struct")

    /**
     * 构造 profile。
     *
     * [kernelImage] 是解包后的内核镜像（ELF 或 raw）。失败时返回带原因的异常，
     * 不做任何"猜一个地址填进去"的兜底——错误的偏移会写坏内核内存。
     */
    fun build(
        kernelImage: ByteArray,
        manufacturer: String,
        deviceModel: String,
        buildString: String,
    ): Result<SharkMotoProfile> {
        val symbols = try {
            Kallsyms.parse(kernelImage)
        } catch (error: Throwable) {
            return Result.failure(
                SharkMotoProfileException(
                    "kallsymsUnreadable",
                    error.message ?: "kallsyms 解析失败",
                ),
            )
        }

        val missing = REQUIRED_SYMBOLS.filter { !symbols.containsKey(it) }
        if (missing.isNotEmpty()) {
            return Result.failure(
                SharkMotoProfileException(
                    "missingSymbols",
                    "必需符号缺失：${missing.joinToString(", ")}",
                ),
            )
        }

        val release = kernelReleaseOf(kernelImage)
            ?: return Result.failure(
                SharkMotoProfileException("noRelease", "镜像里找不到内核版本串"),
            )

        val timerSite = findCallSite(kernelImage, symbols, TIMER_ANCHORS, window = 300)
            ?: return Result.failure(
                SharkMotoProfileException("noTimerSite", "找不到定时器调用点"),
            )
        val copySite = findCallSite(kernelImage, symbols, COPY_ANCHORS, window = 800)
            ?: return Result.failure(
                SharkMotoProfileException("noCopySite", "找不到任务结构拷贝调用点"),
            )

        return Result.success(
            SharkMotoProfile(
                release = release,
                model = buildModel(manufacturer, deviceModel, buildString),
                engine = engineOf(release),
                timerSite = hex(timerSite),
                timerLow21 = hex(timerSite and LOW21_MASK),
                copyLow21 = hex(copySite and LOW21_MASK),
                selinuxState = hex(symbols.getValue("selinux_state")),
                panicOnWarn = hex(symbols["panic_on_warn"] ?: 0L),
                rootUser = hex(symbols["root_user"] ?: 0L),
                initUserNs = hex(symbols.getValue("init_user_ns")),
                initUcounts = hex(symbols["init_ucounts"] ?: 0L),
                initGroups = hex(symbols["init_groups"] ?: 0L),
                siteMask = hex(SITE_MASK),
            ),
        )
    }

    /** 机型串：`厂商 型号 (内核 build 串)`。 */
    private fun buildModel(manufacturer: String, deviceModel: String, buildString: String): String {
        val vendor = manufacturer.replaceFirstChar { it.uppercaseChar() }
        return "$vendor $deviceModel ($buildString)"
    }

    /** 引擎标签；上游按版本串硬编码，属于命名约定而非算法。 */
    private fun engineOf(release: String): String = when {
        release.contains("6.6.118") -> "CVE66118"
        release.contains("6.12.") -> "CVE61269"
        release.contains("6.1.") -> "CVE61"
        else -> "CVE61"
    }

    /**
     * 从镜像里抠内核版本串。
     *
     * 内核镜像里的 banner 形如 `Linux version 6.1.166-...`，取到行尾。
     */
    private fun kernelReleaseOf(image: ByteArray): String? {
        val marker = "Linux version ".toByteArray()
        val index = indexOf(image, marker)
        if (index < 0) return null
        var end = index + marker.size
        while (end < image.size && image[end] != '\n'.code.toByte() && image[end] != 0.toByte()) {
            end++
        }
        return String(image, index + marker.size, end - index - marker.size).trim()
            .ifEmpty { null }
    }

    /**
     * 找锚点函数附近的调用点。
     *
     * 锚点符号给出函数入口，调用点就在它之后一小段里：扫到第一个
     * `ADRP + ADD` 定位的目标，再看 12 条指令内有没有 `BLR`，命中就取返回地址
     * （`BLR+4`）。这是 AArch64 编译器生成「调完继续执行」的固定形态。
     */
    private fun findCallSite(
        image: ByteArray,
        symbols: Map<String, Long>,
        anchors: List<String>,
        window: Int,
    ): Long? {
        for (anchor in anchors) {
            val base = symbols[anchor] ?: continue
            val offset = Kallsyms.fileOffsetOf(image, base) ?: continue
            val site = scanForBlr(image, offset, window) ?: continue
            return base + (site - offset)
        }
        return null
    }

    /**
     * 在 [offset] 起的 [window] 字节里找 `ADRP + ADD` 后跟 `BLR` 的模式。
     *
     * 返回命中位置的**文件偏移**，调用方换算成虚拟地址。
     */
    private fun scanForBlr(image: ByteArray, offset: Int, window: Int): Int? {
        val limit = minOf(offset + window, image.size - 4)
        var index = offset
        while (index < limit) {
            val word = readWord(image, index) ?: return null
            val op = (word ushr 26) and 0x3F
            // ADRP 的 opcode 是 1001000（高 7 位）。
            if (op != 0x24) {
                index += 4
                continue
            }
            // 往后 12 条指令内找 BLR（0xd63f0000，掩码 0xfffffc1f）
            var probe = index + 4
            var steps = 0
            while (probe < limit && steps < 12) {
                val candidate = readWord(image, probe) ?: break
                val mask = 0xFFFFFC1Fu.toInt()
                val blr = 0xD63F0000u.toInt()
                if ((candidate and mask) == blr) {
                    return probe
                }
                probe += 4
                steps++
            }
            index += 4
        }
        return null
    }

    private fun readWord(image: ByteArray, offset: Int): Int? {
        if (offset < 0 || offset + 4 > image.size) return null
        return ByteBuffer.wrap(image, offset, 4).order(ByteOrder.LITTLE_ENDIAN).int
    }

    private fun hex(value: Long): String = "0x" + value.toULong().toString(16)

    private fun indexOf(haystack: ByteArray, needle: ByteArray): Int {
        if (needle.isEmpty() || haystack.size < needle.size) return -1
        outer@ for (index in 0..haystack.size - needle.size) {
            for (j in needle.indices) {
                if (haystack[index + j] != needle[j]) continue@outer
            }
            return index
        }
        return -1
    }

    /** 低 21 位掩码。 */
    private const val LOW21_MASK = 0x1FFFFFL

    /** 站点掩码常量。 */
    private const val SITE_MASK = 0xFFFFL
}

/** profile 构造失败；`code` 是给上层分诊用的原因码。 */
internal class SharkMotoProfileException(val code: String, override val message: String) :
    Exception(message)
