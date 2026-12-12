package com.huli.aisupass.vivowired

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * ADB 协议的一帧。
 *
 * 六个小端 int32 头加可选 payload：`command`、`arg0`、`arg1`、`dataLength`、
 * `dataChecksum`、`magic`。`magic` 恒为 `command` 按位取反，用来校验帧头没被
 * 传坏——USB 读到的字节流偶尔会错位，不校验就会把垃圾当命令执行。
 */
internal data class AdbFrame(
    val command: Int,
    val arg0: Int,
    val arg1: Int,
    val payload: ByteArray?,
) {
    val dataLength: Int get() = payload?.size ?: 0

    /** 校验和：payload 各字节无符号累加，与上游一致（不是 CRC32）。 */
    val dataChecksum: Int
        get() {
            val bytes = payload ?: return 0
            var sum = 0
            for (byte in bytes) sum += byte.toInt() and 0xFF
            return sum
        }

    val magic: Int get() = command.inv()

    /** 序列化成可直接写 USB 端点的字节。 */
    fun encode(): ByteArray {
        val bytes = payload
        val buffer = ByteBuffer.allocate(HEADER_SIZE + (bytes?.size ?: 0))
        buffer.order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(command)
        buffer.putInt(arg0)
        buffer.putInt(arg1)
        buffer.putInt(dataLength)
        buffer.putInt(dataChecksum)
        buffer.putInt(magic)
        if (bytes != null) buffer.put(bytes)
        return buffer.array()
    }

    /** 帧头是否自洽；不自洽的帧直接丢弃。 */
    fun isValid(): Boolean = command == magic.inv()

    companion object {
        /** ADB 帧头固定 24 字节。 */
        const val HEADER_SIZE = 24

        // 命令常量。这些是 ADB 协议里写死的四字节标识。
        const val A_CNXN = 0x4E584E43 // "CNXN"
        const val A_AUTH = 0x48545541 // "AUTH"
        const val A_OPEN = 0x4E45504F // "OPEN"
        const val A_OKAY = 0x59414B4F // "OKAY"
        const val A_CLSE = 0x45534C43 // "CLSE"
        const val A_WRTE = 0x45545257 // "WRTE"
        const val A_SYNC = 0x434E5953 // "SYNC"

        /** `AUTH` 的 arg0：请求令牌 / 签名 / 公钥。 */
        const val AUTH_TOKEN = 1
        const val AUTH_SIGNATURE = 2
        const val AUTH_RSAPUBLICKEY = 3

        /** 版本号；协议要求两者按位与后不小于 [ADB_VERSION_MIN]。 */
        const val ADB_VERSION = 0x01000001
        const val ADB_VERSION_MIN = 0x01000001

        /** 单次数据上限：协商出来的 `maxdata` 再大也不超过这个值。 */
        const val MAX_PAYLOAD = 1024 * 1024

        /**
         * 从字节流解一帧。
         *
         * 长度不足或 magic 不自洽返回 `null`：宁可让调用方重试，也不要把错位的
         * 字节当成命令。
         */
        fun parse(bytes: ByteArray): AdbFrame? {
            if (bytes.size < HEADER_SIZE) return null
            val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            val command = buffer.int
            val arg0 = buffer.int
            val arg1 = buffer.int
            val length = buffer.int
            buffer.int // checksum，读出来但不比对：上游同样不校验
            val magic = buffer.int
            if (command != magic.inv()) return null
            if (length < 0 || length > MAX_PAYLOAD) return null
            val payload = if (length == 0) {
                null
            } else {
                if (bytes.size < HEADER_SIZE + length) return null
                bytes.copyOfRange(HEADER_SIZE, HEADER_SIZE + length)
            }
            return AdbFrame(command = command, arg0 = arg0, arg1 = arg1, payload = payload)
        }
    }
}
