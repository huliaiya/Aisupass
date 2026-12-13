package com.huli.aisupass.vivowired

import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import java.io.Closeable
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.Signature
import java.security.interfaces.RSAPublicKey
import java.util.Base64

/**
 * 一条直连 USB 的 ADB 会话。
 *
 * vivo / iQOO 的固件在 USB 调试打开后会暴露 ADB 接口，但普通应用拿不到
 * `adb` 可执行文件，也没有 ADB server。这里直接在 USB 端点上实现 ADB 传输
 * 协议：握手（CNXN）→ 授权（AUTH）→ 打开 shell 流（OPEN）→ 读写（WRTE /
 * OKAY / CLSE）。
 *
 * 只实现 shell 流需要的那部分：`SHELL` 服务、同步读写。USB 端点上的字节流
 * 没有分帧，所以读的时候要自己攒够一帧的 24 字节头再按 `dataLength` 取
 * payload。
 */
internal class UsbAdbSession(
    private val connection: UsbDeviceConnection,
    private val usbInterface: UsbInterface,
    private val inEndpoint: UsbEndpoint,
    private val outEndpoint: UsbEndpoint,
) : Closeable {

    private var maxPayload = DEFAULT_MAX_PAYLOAD
    private var nextLocalId = 1
    private var remoteId = 0

    /** 读缓冲：USB 一次给的字节数与帧边界无关。 */
    private val readBuffer = ArrayList<Byte>(4096)

    private val keyPair: KeyPair by lazy { generateKey() }

    /**
     * 建立连接并完成授权。
     *
     * 返回 `false` 表示对端拒绝了连接或授权超时。此时设备上可能弹着「允许 USB
     * 调试」的确认框，需要用户手动点一下再重试。
     */
    fun connect(): Boolean {
        connection.claimInterface(usbInterface, true)
        writeFrame(
            AdbFrame(
                command = AdbFrame.A_CNXN,
                arg0 = AdbFrame.ADB_VERSION,
                arg1 = MAX_PAYLOAD,
                payload = "host::aisupass-wired\u0000".toByteArray(),
            ),
        )

        var frame = readFrame(CONNECT_TIMEOUT_MS) ?: return false
        if (frame.command == AdbFrame.A_AUTH && frame.arg0 == AdbFrame.AUTH_TOKEN) {
            if (!authorize(frame.payload ?: return false)) return false
            frame = readFrame(AUTH_TIMEOUT_MS) ?: return false
        }
        if (frame.command != AdbFrame.A_CNXN) return false

        maxPayload = frame.arg1.coerceIn(1024, MAX_PAYLOAD)
        return true
    }

    /**
     * 完成 AUTH 握手。
     *
     * 先用本机密钥对 token 签名；对端不认这把密钥时再把自己的公钥发过去，让
     * 用户在设备上点「允许」。两条路都走完还没过就是拒绝。
     */
    private fun authorize(token: ByteArray): Boolean {
        val signature = Signature.getInstance("SHA1withRSA").run {
            initSign(keyPair.private)
            update(token)
            sign()
        }
        writeFrame(AdbFrame(AdbFrame.A_AUTH, AdbFrame.AUTH_SIGNATURE, 0, signature))

        var frame = readFrame(CONNECT_TIMEOUT_MS) ?: return false
        if (frame.command == AdbFrame.A_CNXN) {
            // 对端认了这把密钥（之前授权过），直接把这一帧交给调用方。
            pendingFrame = frame
            return true
        }
        if (frame.command != AdbFrame.A_AUTH || frame.arg0 != AdbFrame.AUTH_TOKEN) {
            return false
        }

        writeFrame(AdbFrame(AdbFrame.A_AUTH, AdbFrame.AUTH_RSAPUBLICKEY, 0, publicKeyPayload()))
        frame = readFrame(AUTH_TIMEOUT_MS) ?: return false
        if (frame.command == AdbFrame.A_CNXN) {
            pendingFrame = frame
            return true
        }
        return false
    }

    /** 刚授权通过时多读到的那一帧，交给 [connect] 复用。 */
    private var pendingFrame: AdbFrame? = null

    /**
     * 打开一条 shell 流。
     *
     * `arg0` 是本端流 id，`arg1` 必须为 0（新建）。payload 是 `shell:<命令>\0`。
     */
    fun openShell(command: String): Boolean {
        val localId = nextLocalId++
        writeFrame(
            AdbFrame(
                command = AdbFrame.A_OPEN,
                arg0 = localId,
                arg1 = 0,
                payload = "shell:$command\u0000".toByteArray(),
            ),
        )
        localStreamId = localId

        var frame = takeFrame(OPEN_TIMEOUT_MS) ?: return false
        while (true) {
            when (frame.command) {
                AdbFrame.A_OKAY -> {
                    remoteId = frame.arg0
                    return true
                }
                AdbFrame.A_CLSE -> return false
                else -> frame = takeFrame(OPEN_TIMEOUT_MS) ?: return false
            }
        }
    }

    private var localStreamId = 0

    /**
     * 把 shell 输出读到 `sink`，直到看到退出码标记或超时。
     *
     * ADB 的 shell 流**不保证在命令结束时发 CLSE**：交互式 shell 会一直开着，
     * 等下一个命令。所以不能把 CLSE 当成终局条件，否则一次命令就要等满超时。
     * 真正的终局信号是命令里自己追加的 `__EXIT__<code>` 标记。
     */
    fun readShellOutput(sink: (String) -> Unit, timeoutMs: Int): Int {
        val deadline = System.currentTimeMillis() + timeoutMs
        val collected = StringBuilder()
        while (System.currentTimeMillis() < deadline) {
            val frame = takeFrame(READ_TIMEOUT_MS) ?: continue
            when (frame.command) {
                AdbFrame.A_WRTE -> {
                    val text = frame.payload?.toString(Charsets.UTF_8) ?: ""
                    if (text.isNotEmpty()) {
                        collected.append(text)
                        sink(text)
                        // 标记到了就说明命令结束，不必再等 CLSE。
                        if (text.contains(EXIT_MARKER)) {
                            writeFrame(
                                AdbFrame(AdbFrame.A_OKAY, localStreamId, remoteId, null),
                            )
                            return parseExitCode(collected.toString())
                        }
                    }
                    // 每收到一块都要回 OKAY，否则对端不会再发下一块。
                    writeFrame(AdbFrame(AdbFrame.A_OKAY, localStreamId, remoteId, null))
                }
                AdbFrame.A_CLSE -> return parseExitCode(collected.toString())
                else -> Unit
            }
        }
        return parseExitCode(collected.toString())
    }

    /**
     * 发一块输入给远端 shell。
     *
     * 输入要走 WRTE，且对端回 OKAY 之后才能发下一块，否则会丢字节。
     */
    fun writeShellInput(data: ByteArray) {
        var offset = 0
        while (offset < data.size) {
            val size = minOf(maxPayload, data.size - offset)
            val chunk = data.copyOfRange(offset, offset + size)
            writeFrame(AdbFrame(AdbFrame.A_WRTE, localStreamId, remoteId, chunk))
            takeFrame(READ_TIMEOUT_MS)
            offset += size
        }
    }

    override fun close() {
        try {
            if (localStreamId != 0 && remoteId != 0) {
                writeFrame(AdbFrame(AdbFrame.A_CLSE, localStreamId, remoteId, null))
            }
        } catch (_: IOException) {
            // 已经断开时关闭流没有意义，忽略。
        }
        runCatching { connection.releaseInterface(usbInterface) }
        runCatching { connection.close() }
    }

    // ---- 帧读写 ----

    private fun writeFrame(frame: AdbFrame) {
        val bytes = frame.encode()
        var offset = 0
        while (offset < bytes.size) {
            val written = connection.bulkTransfer(
                outEndpoint,
                bytes,
                offset,
                bytes.size - offset,
                WRITE_TIMEOUT_MS,
            )
            if (written <= 0) throw IOException("USB 写入失败：offset=$offset")
            offset += written
        }
    }

    /** 读一帧；缓冲不够时继续从端点读。超时返回 `null`。 */
    private fun takeFrame(timeoutMs: Int): AdbFrame? = pendingFrame?.also { pendingFrame = null }
        ?: readFrame(timeoutMs)

    private fun readFrame(timeoutMs: Int): AdbFrame? {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            if (readBuffer.size >= AdbFrame.HEADER_SIZE) {
                val header = ByteArray(AdbFrame.HEADER_SIZE) { readBuffer[it] }
                val length = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN).getInt(12)
                if (length in 0..maxPayload && readBuffer.size >= AdbFrame.HEADER_SIZE + length) {
                    val whole = ByteArray(AdbFrame.HEADER_SIZE + length) { readBuffer[it] }
                    repeat(AdbFrame.HEADER_SIZE + length) { readBuffer.removeAt(0) }
                    return AdbFrame.parse(whole)
                }
            }
            val chunk = ByteArray(maxPayload.coerceAtMost(16384))
            val read = connection.bulkTransfer(inEndpoint, chunk, chunk.size, READ_TIMEOUT_MS)
            if (read > 0) {
                for (index in 0 until read) readBuffer.add(chunk[index])
            }
        }
        return null
    }

    /** 公钥 payload：`<base64(modulus)> <base64(exponent)> aisupass@host\0`。 */
    private fun publicKeyPayload(): ByteArray {
        val key = keyPair.public as RSAPublicKey
        val encoder = Base64.getEncoder()
        val modulus = encoder.encodeToString(unsigned(key.modulus.toByteArray()))
        val exponent = encoder.encodeToString(unsigned(key.publicExponent.toByteArray()))
        return "$modulus $exponent aisupass@host\u0000".toByteArray()
    }

    /** 去掉 BigInteger 补的前导 0，ADB 要求裸字节。 */
    private fun unsigned(bytes: ByteArray): ByteArray =
        if (bytes.size > 1 && bytes[0] == 0.toByte()) bytes.copyOfRange(1, bytes.size) else bytes

    private fun generateKey(): KeyPair =
        KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()

    /** 从输出里抠 `__EXIT__=<code>`；没有标记时按 `-1` 处理。 */
    private fun parseExitCode(text: String): Int {
        val marker = EXIT_MARKER
        val index = text.lastIndexOf(marker)
        if (index < 0) return -1
        val rest = text.substring(index + marker.length).trim()
        return rest.substringBefore('\n').substringBefore(' ').toIntOrNull() ?: -1
    }

    private companion object {
        const val DEFAULT_MAX_PAYLOAD = 256 * 1024
        const val MAX_PAYLOAD = 1024 * 1024
        const val WRITE_TIMEOUT_MS = 5000
        const val READ_TIMEOUT_MS = 2000
        const val CONNECT_TIMEOUT_MS = 15000
        const val AUTH_TIMEOUT_MS = 60000
        const val OPEN_TIMEOUT_MS = 15000

        /** 与 `readShellOutput` 的调用方约定：远端命令输出末尾必须带这个标记。 */
        const val EXIT_MARKER = "__EXIT__="
    }
}

/** 在 USB 设备列表里挑一个可用的 ADB 接口。 */
internal fun findAdbDevice(manager: UsbManager): UsbDevice? =
    manager.deviceList.values.firstOrNull { device ->
        device.interfaceCount > 0 && device.getInterface(0).interfaceClass == 0xFF
    }
