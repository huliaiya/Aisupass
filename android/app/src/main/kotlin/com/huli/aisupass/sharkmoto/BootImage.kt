package com.huli.aisupass.sharkmoto

import org.apache.commons.compress.compressors.lz4.FramedLZ4CompressorInputStream
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.GZIPInputStream

internal class BootImageException(message: String, cause: Throwable? = null) :
    Exception(message, cause)

internal enum class BootCompression(val label: String) {
    NONE("未压缩"),
    GZIP("gzip"),
    LZ4_LEGACY("lz4-legacy"),
    LZ4_FRAME("lz4-frame"),
    ZSTD("zstd"),
}

internal data class BootKernel(val bytes: ByteArray, val compression: BootCompression)

internal object BootImage {
    private val ANDROID_MAGIC = byteArrayOf(0x41, 0x4E, 0x44, 0x52, 0x4F, 0x49, 0x44, 0x21) // ANDROID!
    private val VENDOR_MAGIC = byteArrayOf(0x56, 0x4E, 0x44, 0x52, 0x42, 0x4F, 0x4F, 0x54) // VNDRBOOT
    private val GZIP_MAGIC = byteArrayOf(0x1F, 0x8B.toByte())
    private val LZ4_LEGACY_MAGIC = byteArrayOf(0x02, 0x21, 0x4C, 0x18)
    private val LZ4_FRAME_MAGIC = byteArrayOf(0x04, 0x22, 0x4D, 0x18)
    private val ZSTD_MAGIC = byteArrayOf(0x28, 0xB5.toByte(), 0x2F, 0xFD.toByte())
    private val VALID_PAGE_SIZES = setOf(2048, 4096, 8192, 16384, 32768, 65536)
    private const val MAX_KERNEL_SIZE = 256 * 1024 * 1024

    fun extractKernel(boot: ByteArray): Result<BootKernel> = runCatching {
        val info = parseHeader(boot)
        val compressed = extractSegment(boot, info)
        val compression = detectCompression(compressed)
        val kernel = decompress(compressed, compression)
        BootKernel(kernel, compression)
    }

    private fun parseHeader(boot: ByteArray): BootInfo {
        if (boot.size < 8) throw BootImageException("不是 Android boot 镜像（magic 对不上 v0~v4）")
        if (boot.startsWith(VENDOR_MAGIC)) {
            throw BootImageException("这是 vendor_boot.img，请选 boot.img")
        }
        if (!boot.startsWith(ANDROID_MAGIC)) {
            throw BootImageException("不是 Android boot 镜像（magic 对不上 v0~v4）：${describeForeignFormat(boot)}")
        }

        val header = ByteBuffer.wrap(boot).order(ByteOrder.LITTLE_ENDIAN)
        val kernelSize = header.getInt(8)
        if (kernelSize < 0) throw BootImageException("boot 头不合法：kernel_size 为负数")

        val version = if (boot.size >= 44) header.getInt(40) else 0
        val kernelOffset = when (version) {
            in 3..4 -> 4096L
            else -> {
                val rawPageSize = if (boot.size >= 40) header.getInt(36) else 0
                if (rawPageSize !in VALID_PAGE_SIZES) {
                    throw BootImageException("boot 头不合法：page_size=$rawPageSize")
                }
                rawPageSize.toLong()
            }
        }

        // init_boot 没有内核段；月虹也在这里截断，避免后续拿 ramdisk 当内核搜 kallsyms。
        if (kernelSize <= 0) {
            throw BootImageException("该镜像不含内核（init_boot 只有 ramdisk），请选择 boot.img")
        }
        return BootInfo(kernelOffset, kernelSize)
    }

    private fun extractSegment(boot: ByteArray, info: BootInfo): ByteArray {
        if (info.kernelSize > MAX_KERNEL_SIZE) {
            throw BootImageException("内核段大小超出支持范围：${info.kernelSize} 字节")
        }
        val start = info.kernelOffset.toInt()
        val end = try {
            Math.addExact(start, info.kernelSize)
        } catch (_: ArithmeticException) {
            throw BootImageException("内核段大小超出支持范围：${info.kernelSize} 字节")
        }
        if (end > boot.size) {
            throw BootImageException("boot 镜像内核段被截断：需要 $end 字节，实际 ${boot.size} 字节")
        }
        return boot.copyOfRange(start, end)
    }

    private fun detectCompression(bytes: ByteArray): BootCompression = when {
        bytes.startsWith(GZIP_MAGIC) -> BootCompression.GZIP
        bytes.startsWith(LZ4_LEGACY_MAGIC) -> BootCompression.LZ4_LEGACY
        bytes.startsWith(LZ4_FRAME_MAGIC) -> BootCompression.LZ4_FRAME
        bytes.startsWith(ZSTD_MAGIC) -> BootCompression.ZSTD
        else -> BootCompression.NONE
    }

    private fun decompress(bytes: ByteArray, compression: BootCompression): ByteArray {
        if (compression == BootCompression.NONE) return bytes
        if (compression == BootCompression.LZ4_LEGACY) return decompressLz4Legacy(bytes)
        val input = when (compression) {
            BootCompression.GZIP -> GZIPInputStream(ByteArrayInputStream(bytes))
            BootCompression.LZ4_FRAME -> FramedLZ4CompressorInputStream(ByteArrayInputStream(bytes))
            else -> throw BootImageException(
                "内核解压失败：不支持的压缩格式 ${compression.label}；请在电脑上解压成裸内核后重新导入"
            )
        }
        return input.use { stream ->
            try {
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    output.write(buffer, 0, count)
                }
                if (output.size() == 0) throw BootImageException("内核解压失败：${compression.label} 解出空数据")
                output.toByteArray()
            } catch (error: IOException) {
                throw BootImageException("内核解压失败（${compression.label}）：${error.message ?: error.javaClass.simpleName}", error)
            }
        }
    }

    private fun decompressLz4Legacy(bytes: ByteArray): ByteArray {
        // 前 4 字节是 legacy 魔数，之后是「长度 + LZ4 block」序列。
        val source = ByteBuffer.wrap(bytes, 4, bytes.size - 4).order(ByteOrder.LITTLE_ENDIAN)
        val output = ByteArrayOutputStream()
        while (source.remaining() >= 4) {
            val blockSize = source.int
            if (blockSize <= 0 || blockSize > MAX_KERNEL_SIZE || blockSize > source.remaining()) {
                throw BootImageException("内核解压失败（lz4-legacy）：块长度不合法")
            }
            val blockEnd = source.position() + blockSize
            while (source.position() < blockEnd) {
                val token = source.get().toInt() and 0xFF
                var literalLength = token ushr 4
                if (literalLength == 15) {
                    while (true) {
                        if (source.position() >= blockEnd) {
                            throw BootImageException("内核解压失败（lz4-legacy）：字面量长度被截断")
                        }
                        val extra = source.get().toInt() and 0xFF
                        literalLength += extra
                        if (extra != 255) break
                    }
                }
                if (source.position() + literalLength > blockEnd) {
                    throw BootImageException("内核解压失败（lz4-legacy）：字面量被截断")
                }
                repeat(literalLength) { output.write(source.get().toInt() and 0xFF) }
                if (source.position() >= blockEnd) break
                if (source.position() + 2 > blockEnd) {
                    throw BootImageException("内核解压失败（lz4-legacy）：回引被截断")
                }
                val offset = (source.get().toInt() and 0xFF) or ((source.get().toInt() and 0xFF) shl 8)
                if (offset <= 0 || offset > output.size()) {
                    throw BootImageException("内核解压失败（lz4-legacy）：回引偏移越界")
                }
                var matchLength = token and 0x0F
                if (matchLength == 15) {
                    while (true) {
                        if (source.position() >= blockEnd) {
                            throw BootImageException("内核解压失败（lz4-legacy）：匹配长度被截断")
                        }
                        val extra = source.get().toInt() and 0xFF
                        matchLength += extra
                        if (extra != 255) break
                    }
                }
                val size = output.size()
                val out = output.toByteArray()
                repeat(matchLength + 4) { i -> output.write(out[size - offset + i % offset].toInt()) }
            }
        }
        if (output.size() == 0) throw BootImageException("内核解压失败（lz4-legacy）：解出空数据")
        return output.toByteArray()
    }

    // 只用于错误提示：识别出「整个文件被压过」时告诉用户先在电脑上解开。
    private fun describeForeignFormat(boot: ByteArray): String = when {
        boot.size >= 4 && boot[0].toInt() and 0xFF == 0x28 &&
            boot[1].toInt() and 0xFF == 0xB5 &&
            boot[2].toInt() and 0xFF == 0x2F &&
            boot[3].toInt() and 0xFF == 0xFD -> "这个文件整个是 zstd 压缩流，不是 boot.img；先在电脑上 zstd -d 解开再导入"
        boot.startsWith(GZIP_MAGIC) -> "这个文件整个是 gzip 压缩流，不是 boot.img；先在电脑上解开再导入"
        boot.startsWith(LZ4_LEGACY_MAGIC) || boot.startsWith(LZ4_FRAME_MAGIC) -> "这个文件整个是 lz4 压缩流，不是 boot.img；先在电脑上 lz4 -d 解开再导入"
        else -> "把 payload.bin 里的 boot.img 抽出来再导入"
    }

    private fun ByteArray.startsWith(prefix: ByteArray): Boolean {
        if (size < prefix.size) return false
        for (i in prefix.indices) {
            if (this[i] != prefix[i]) return false
        }
        return true
    }

    private data class BootInfo(val kernelOffset: Long, val kernelSize: Int)
}
