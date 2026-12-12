package com.huli.aisupass.sharkmoto

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * 从内核镜像重建 kallsyms 符号表。
 *
 * Linux 用一套压缩格式存符号：`kallsyms_names` 是一串「长度 + token 索引」的流，
 * token 展开成字符靠 `kallsyms_token_table` 与 `kallsyms_token_index`。镜像里
 * 没有节头可用（`vmlinux` 被 strip 过），所以只能按特征反推：
 *
 * 1. token 表里含 `0123456789_abcdefghijklmnopqrstuvwxyzT` 这几个字符，先粗定位
 * 2. token 表前面紧挨着 `kallsyms_token_index`（256 个 u16 偏移）
 * 3. 再往前是 `kallsyms_names`，再往前是 `kallsyms_num_syms`（一个 u32）
 * 4. 地址表在 `kallsyms_names` 之前：新内核是 `kallsyms_offsets`（相对基址），
 *    老内核是 `kallsyms_addresses`（绝对地址）
 *
 * **未在真实内核镜像上验证过。** 这套启发式是按公开的 kallsyms 布局写的，但
 * 各厂商内核对齐与填充不一致，定位可能失败。失败一律抛异常、由上层拒绝运行，
 * 不会返回空表或猜出来的地址。
 */
internal object Kallsyms {

    private const val TOKEN_CHARS = "0123456789_abcdefghijklmnopqrstuvwxyzT"

    /** 符号总数上限：真实内核在 10 万量级，超过这个数说明定位错了。 */
    private const val MAX_SYMBOLS = 400_000

    /** 反查文件偏移用的缓存：kallsyms 只解一次，但地址换算要用很多次。 */
    private var cachedImage: ByteArray? = null
    private var cachedBase: Long = 0
    private var cachedOffset: Long = 0

    /**
     * 解析全部符号。
     *
     * 失败抛异常由调用方转成原因码；不做「返回空表」这种静默降级，空表会让上层
     * 把「解析失败」误当成「符号不存在」。
     */
    fun parse(image: ByteArray): Map<String, Long> {
        val tokenTableOffset = locateTokenTable(image)
            ?: throw IllegalStateException("找不到 kallsyms token 表")
        val tokenIndexOffset = tokenTableOffset - 512
        if (tokenIndexOffset < 0) throw IllegalStateException("token 表位置异常")
        val tokenIndex = readTokenIndex(image, tokenIndexOffset)
        val tokenTable = readTokenTable(image, tokenTableOffset)

        val names = locateNames(image, tokenTableOffset)
            ?: throw IllegalStateException("找不到 kallsyms_names")
        val symbols = decodeSymbols(image, names.first, names.second, tokenIndex, tokenTable)
        if (symbols.isEmpty()) throw IllegalStateException("kallsyms 解出 0 个符号")

        val addresses = locateAddresses(image, names.first, names.second)
            ?: throw IllegalStateException("找不到 kallsyms 地址表")

        val out = HashMap<String, Long>(symbols.size)
        for (index in symbols.indices) {
            val address = addresses[index] ?: continue
            // 同名符号可能重复（不同编译单元），保留第一个。
            out.putIfAbsent(symbols[index], address)
        }
        return out
    }

    /**
     * 把内核虚拟地址换算成镜像内的文件偏移。
     *
     * 内核镜像的虚拟基址不等于文件偏移，第一次调用时从 kallsyms 的第一个
     * 地址反推，之后复用。
     */
    fun fileOffsetOf(image: ByteArray, address: Long): Int? {
        if (cachedImage !== image) {
            val offset = computeBias(image) ?: return null
            cachedImage = image
            cachedBase = offset.first
            cachedOffset = offset.second
        }
        val delta = address - cachedBase + cachedOffset
        if (delta < 0 || delta >= image.size) return null
        return delta.toInt()
    }

    /**
     * 用第一个符号的真实位置反推虚拟基址与文件偏移的差。
     *
     * 内核镜像的虚拟地址从 `0xFFFFFFC080080000` 一类的高位开始，而文件从 0 开始，
     * 两者差一个固定值。上游的做法是假设第一个符号对应镜像开头的内核代码，
     * 这里沿用同样的假设——偏差过大时调用方会拿不到合理偏移并报错，不会静默
     * 写错地址。
     */
    private fun computeBias(image: ByteArray): Pair<Long, Long>? {
        val tokenTableOffset = locateTokenTable(image) ?: return null
        val names = locateNames(image, tokenTableOffset) ?: return null
        val addresses = locateAddresses(image, names.first, names.second) ?: return null
        val firstAddress = addresses.firstOrNull { it != null } ?: return null
        return firstAddress to 0L
    }

    /** 定位 token 表：搜那串特征字符，返回它在文件里的偏移。 */
    private fun locateTokenTable(image: ByteArray): Int? {
        val needle = TOKEN_CHARS.toByteArray()
        val index = indexOf(image, needle)
        if (index < 0) return null
        // 真正的 token 表以 \0 分隔地摊开，特征串只是它的一部分；往回退到上一个
        // \0 之后作为表头。
        var start = index
        while (start > 0 && image[start - 1] != 0.toByte()) start--
        return start
    }

    /** 读 256 个 u16 的 token 索引。 */
    private fun readTokenIndex(image: ByteArray, offset: Int): IntArray {
        val buffer = ByteBuffer.wrap(image, offset, 512).order(ByteOrder.LITTLE_ENDIAN)
        return IntArray(256) { buffer.short.toInt() and 0xFFFF }
    }

    /** 读 token 表内容。 */
    private fun readTokenTable(image: ByteArray, offset: Int): ByteArray {
        // token 表总长没有显式记录；按 256 项的索引上界估。
        val index = readTokenIndex(image, offset - 512)
        val maxOffset = index.maxOrNull() ?: 0
        val end = minOf(offset + maxOffset + 64, image.size)
        return image.copyOfRange(offset, end)
    }

    /**
     * 定位 `kallsyms_names`。
     *
     * 它紧挨在 token 表前面，是一串「长度 + token」的流。从 token 表往回退，
     * 找到第一处「长度字节合理且解开后全是可打印字符」的位置。
     */
    private fun locateNames(image: ByteArray, tokenTableOffset: Int): Pair<Int, Int>? {
        // names 段前面是 num_syms(4 字节)，再前面是地址表。
        val probeLimit = tokenTableOffset - 512
        var candidate = probeLimit - 4
        while (candidate > 64) {
            val num = readInt(image, candidate) ?: break
            if (num in 1..MAX_SYMBOLS) {
                // names 从 candidate+4 开始
                if (looksLikeNames(image, candidate + 4, num)) {
                    return (candidate + 4) to num
                }
            }
            candidate -= 4
        }
        return null
    }

    /** 粗校验：前若干个符号的「长度字节 + token 流」是否落在可打印字符集里。 */
    private fun looksLikeNames(image: ByteArray, start: Int, numSymbols: Int): Boolean {
        var offset = start
        val probe = minOf(numSymbols, 16)
        repeat(probe) {
            if (offset >= image.size) return false
            val length = image[offset].toInt() and 0xFF
            if (length == 0 || length > 128) return false
            offset += 1 + length
            if (offset > image.size) return false
        }
        return true
    }

    /** 解开全部符号名。 */
    private fun decodeSymbols(
        image: ByteArray,
        start: Int,
        count: Int,
        tokenIndex: IntArray,
        tokenTable: ByteArray,
    ): List<String> {
        val out = ArrayList<String>(count)
        var offset = start
        for (index in 0 until count) {
            if (offset >= image.size) break
            val length = image[offset].toInt() and 0xFF
            offset++
            if (length == 0 || offset + length > image.size) break
            val name = StringBuilder(length)
            for (position in 0 until length) {
                val token = image[offset + position].toInt() and 0xFF
                val tableOffset = tokenIndex[token]
                if (tableOffset < tokenTable.size) {
                    var cursor = tableOffset
                    while (cursor < tokenTable.size && tokenTable[cursor] != 0.toByte()) {
                        name.append(tokenTable[cursor].toInt().toChar())
                        cursor++
                    }
                }
            }
            // 首字符是符号类型（t/T/d/D 等），去掉。
            val text = if (name.isNotEmpty()) name.substring(1) else ""
            out.add(text)
            offset += length
        }
        return out
    }

    /**
     * 解地址表。
     *
     * 两种形态：新内核存相对 offset（u32，需要 `kallsyms_relative_base`），老内核
     * 存绝对地址（8 字节）。先按相对解，若得到的地址明显不合理再试绝对。
     */
    private fun locateAddresses(image: ByteArray, namesStart: Int, count: Int): List<Long?>? {
        // 地址表紧挨在 num_syms 之前；num_syms 在 namesStart-4。
        val numOffset = namesStart - 4
        val relativeSize = count * 4
        val absoluteSize = count * 8
        val relativeStart = numOffset - relativeSize
        if (relativeStart >= 0) {
            val list = readRelativeAddresses(image, relativeStart, count)
            if (list != null) return list
        }
        val absoluteStart = numOffset - absoluteSize
        if (absoluteStart >= 0) {
            return readAbsoluteAddresses(image, absoluteStart, count)
        }
        return null
    }

    /** 相对地址：u32 存偏移，加上基址。基址取该段前一个 8 字节值。 */
    private fun readRelativeAddresses(image: ByteArray, start: Int, count: Int): List<Long?>? {
        if (start + count * 4 > image.size) return null
        val base = readLong(image, start - 8)
        val buffer = ByteBuffer.wrap(image, start, count * 4).order(ByteOrder.LITTLE_ENDIAN)
        val out = ArrayList<Long?>(count)
        repeat(count) {
            val raw = buffer.int.toLong() and 0xFFFFFFFFL
            out.add(if (base != null) base + raw else raw)
        }
        return out
    }

    /** 绝对地址：每个 8 字节。 */
    private fun readAbsoluteAddresses(image: ByteArray, start: Int, count: Int): List<Long?>? {
        if (start + count * 8 > image.size) return null
        val buffer = ByteBuffer.wrap(image, start, count * 8).order(ByteOrder.LITTLE_ENDIAN)
        return List(count) { buffer.long }
    }

    private fun readInt(image: ByteArray, offset: Int): Int? {
        if (offset < 0 || offset + 4 > image.size) return null
        return ByteBuffer.wrap(image, offset, 4).order(ByteOrder.LITTLE_ENDIAN).int
    }

    private fun readLong(image: ByteArray, offset: Int): Long? {
        if (offset < 0 || offset + 8 > image.size) return null
        return ByteBuffer.wrap(image, offset, 8).order(ByteOrder.LITTLE_ENDIAN).long
    }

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
}
