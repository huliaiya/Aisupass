package com.huli.aisupass.sharkmoto

import android.content.Context
import java.io.File

/**
 * Shark-Moto 的内核模块资源。
 *
 * 上游只给了一个模块：`android14-6.1_kernelsu.ko`（GPL，`license=GPL`、
 * `vermagic=6.1.166-dirty`）。模块跟内核构建绑定，只对 `6.1` 系列且
 * `modversions` 兼容的内核有效，别系列直接拒绝而不是硬塞。
 */
internal class SharkMotoAssets(private val context: Context) {

    private val assetPath = "escalation/shark_moto/android14-6.1_kernelsu.ko"

    /** 模块能加载的内核系列。 */
    val supportedSeries: Set<String> = setOf("6.1")

    /** 解包模块到临时目录，返回本地路径；资产缺失返回 `null`。 */
    fun extract(): String? = try {
        val dir = File(context.cacheDir, "shark_moto").apply { mkdirs() }
        val target = File(dir, "kernelsu.ko")
        context.assets.open(assetPath).use { input ->
            target.outputStream().use { output -> input.copyTo(output) }
        }
        target.absolutePath
    } catch (_: Exception) {
        null
    }

    /** 内核系列能否用这份模块。 */
    fun supports(kernelSeries: String): Boolean = supportedSeries.contains(kernelSeries)
}
