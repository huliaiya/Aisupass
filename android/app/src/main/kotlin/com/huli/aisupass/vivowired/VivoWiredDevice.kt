package com.huli.aisupass.vivowired

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 界面上展示的一台候选设备。
 *
 * [label] 在发现阶段就拼好，而不是留给 Dart 侧再去拼：厂商名与序列号只能通过
 * [UsbDevice] 的 getter 读到，跨桥传不了这个对象。
 */
internal data class WiredDeviceInfo(
    val deviceId: Int,
    val label: String,
    val vendorId: Int,
    val productId: Int,
    val hasPermission: Boolean,
)

/**
 * vivo / iQOO 有线模式的本机侧入口：发现设备、拿 USB 权限、开会话。
 *
 * 不含提权编排，也不做 ADB 协议本身的事——协议在 [UsbAdbSession] 里。
 * 会话由这里持有，[close] 统一收尾：USB 连接不关会跟着进程一直占着接口。
 */
internal class VivoWiredDevice(private val context: Context) {

    private val usbManager: UsbManager =
        context.applicationContext.getSystemService(UsbManager::class.java)

    /** 本进程打开过的会话，[close] 时统一收尾。 */
    private val sessions = mutableListOf<UsbAdbSession>()

    /** 列出带 ADB 接口（厂商自定义类）的 USB 设备。 */
    fun listCandidates(): List<WiredDeviceInfo> =
        usbManager.deviceList.values
            .filter { adbInterface(it) != null }
            .map { device ->
                WiredDeviceInfo(
                    deviceId = device.deviceId,
                    label = buildLabel(device),
                    vendorId = device.vendorId,
                    productId = device.productId,
                    hasPermission = hasPermission(device),
                )
            }

    fun hasPermission(device: UsbDevice): Boolean = usbManager.hasPermission(device)

    /**
     * 按 `deviceId` 申请权限。
     *
     * 桥接层只拿得到 id，[UsbDevice] 过不了通道；设备在申请期间被拔掉时直接
     * 按失败返回。
     */
    fun requestPermissionById(deviceId: Int): Boolean {
        val device = usbManager.deviceList.values.firstOrNull { it.deviceId == deviceId }
            ?: return false
        return requestPermission(device)
    }

    /**
     * 弹系统授权框并阻塞等到结果。
     *
     * USB 权限不走运行时权限接口，结果只从 `ACTION_USB_PERMISSION` 广播里回来，
     * 所以这里注册一个一次性接收器同步等待：调用方拿到 true 之后才能
     * `openDevice`，否则拿到的是空连接。
     */
    fun requestPermission(device: UsbDevice): Boolean {
        if (usbManager.hasPermission(device)) return true

        val granted = AtomicBoolean(false)
        val latch = CountDownLatch(1)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: Context, intent: Intent) {
                if (intent.action != ACTION_USB_PERMISSION) return
                // 只信授权结果这个附加字段；EXTRA_DEVICE 在部分 ROM 上缺失，
                // 拿它做判据会把「已授权」当成「另一台设备」丢掉。
                granted.set(intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false))
                latch.countDown()
            }
        }

        // 广播默认回主线程；调用方如果就在主线程上阻塞等，会跟分发死锁。
        // 把接收器挂到自己的 looper 上，无论谁在等都能收到结果。
        val dispatcher = HandlerThread("vivo-usb-permission").apply { start() }
        registerPermissionReceiver(
            receiver,
            IntentFilter(ACTION_USB_PERMISSION),
            Handler(dispatcher.looper),
        )
        return try {
            val intent = Intent(ACTION_USB_PERMISSION).setPackage(context.packageName)
            // 系统要把 EXTRA_PERMISSION_GRANTED 回填进这个 Intent，
            // 所以 PendingIntent 必须可变：高版本默认不可变，回填会直接失败。
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or MUTABLE_FLAG
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                PERMISSION_REQUEST_CODE,
                intent,
                flags,
            )
            usbManager.requestPermission(device, pendingIntent)
            // 用户可能一直不点系统授权框，等满超时就按拒绝处理，
            // 否则调用方的线程会挂死。
            latch.await(PERMISSION_TIMEOUT_MS, TimeUnit.MILLISECONDS)
            granted.get()
        } finally {
            runCatching { context.unregisterReceiver(receiver) }
            dispatcher.quitSafely()
        }
    }

    /**
     * 按 `deviceId` 打开一条会话；任何一步缺失都返回 `null`。
     *
     * 这里只构造对象，不 `claimInterface`：[UsbAdbSession.connect] 自己会认领，
     * 提前认领会让它在握手阶段拿不到端点。
     */
    fun openSession(deviceId: Int): UsbAdbSession? {
        val device = usbManager.deviceList.values.firstOrNull { it.deviceId == deviceId }
            ?: return null
        // 没有权限时 openDevice 只会给空连接，提前挡掉更省事。
        if (!usbManager.hasPermission(device)) return null
        val usbInterface = adbInterface(device) ?: return null
        val inEndpoint = bulkEndpoint(usbInterface, UsbConstants.USB_DIR_IN) ?: return null
        val outEndpoint = bulkEndpoint(usbInterface, UsbConstants.USB_DIR_OUT) ?: return null
        val connection = usbManager.openDevice(device) ?: return null
        return UsbAdbSession(connection, usbInterface, inEndpoint, outEndpoint)
            .also { sessions += it }
    }

    /** 关闭全部会话；页面销毁时调用，否则 USB 连接会跟着进程泄漏。 */
    fun close() {
        sessions.forEach { runCatching { it.close() } }
        sessions.clear()
    }

    /**
     * 在目标机上跑一条 shell，返回 `exitCode` / `output` / `timedOut`。
     *
     * 命令末尾要自己拼退出码标记：[UsbAdbSession.readShellOutput] 靠它认退出码，
     * ADB 的 shell 流本身不带退出码。
     */
    fun runShell(deviceId: Int, command: String, timeoutMs: Int): Map<String, Any?> {
        val session = openSession(deviceId)
            ?: return shellFailure("目标设备不存在或没有 USB 权限")
        val startedAt = System.currentTimeMillis()
        val builder = StringBuilder()
        return try {
            if (!session.connect()) return shellFailure("ADB 握手失败，请确认设备上已允许 USB 调试")
            val wrapped = "$command; echo $EXIT_MARKER\$?"
            if (!session.openShell(wrapped)) return shellFailure("打开 shell 流失败")
            val exitCode = session.readShellOutput({ builder.append(it) }, timeoutMs)
            // 拿不到退出码且耗时已经撞到上限，才算超时；否则是命令本身返回了非零码。
            val timedOut = exitCode < 0 && System.currentTimeMillis() - startedAt >= timeoutMs
            mapOf(
                "exitCode" to exitCode,
                "output" to stripExitMarker(builder.toString()),
                "timedOut" to timedOut,
            )
        } finally {
            runCatching { session.close() }
            sessions -= session
        }
    }

    private fun shellFailure(reason: String): Map<String, Any?> =
        mapOf("exitCode" to -1, "output" to reason, "timedOut" to false)

    /** 标记是为解析退出码加的，不该落到调用方看到的输出里。 */
    private fun stripExitMarker(text: String): String {
        val index = text.lastIndexOf(EXIT_MARKER)
        return if (index < 0) text else text.substring(0, index).trimEnd()
    }

    /** ADB 接口是厂商自定义类（0xFF），与 [findAdbDevice] 的筛选条件一致。 */
    private fun adbInterface(device: UsbDevice): UsbInterface? =
        (0 until device.interfaceCount)
            .map { device.getInterface(it) }
            .firstOrNull { it.interfaceClass == UsbConstants.USB_CLASS_VENDOR_SPEC }

    private fun bulkEndpoint(usbInterface: UsbInterface, direction: Int): UsbEndpoint? =
        (0 until usbInterface.endpointCount)
            .map { usbInterface.getEndpoint(it) }
            .firstOrNull {
                it.type == UsbConstants.USB_ENDPOINT_XFER_BULK && it.direction == direction
            }

    /**
     * 拼「厂商 型号 · USB=VVVV:PPPP · 序列号=...」。
     *
     * 三个 getter 都会抛：序列号在未授权的设备上返回空，部分 ROM 的厂商名字段
     * 甚至直接抛异常，任一失败都不能让整张列表塌掉。
     */
    private fun buildLabel(device: UsbDevice): String {
        val names = listOfNotNull(
            safeRead { device.manufacturerName },
            safeRead { device.productName },
        ).filter { it.isNotBlank() }.distinct()
        val head = names.joinToString(" ").ifBlank { FALLBACK_LABEL }
        val serial = safeRead { device.serialNumber }?.takeIf { it.isNotBlank() }
        return buildString {
            append(head)
            append(" · USB=")
            append("%04X:%04X".format(device.vendorId, device.productId))
            if (serial != null) append(" · 序列号=").append(serial)
        }
    }

    private fun safeRead(read: () -> String?): String? =
        try {
            read()
        } catch (_: Exception) {
            null
        }

    /** API 33 起动态注册必须声明导出来源；系统广播用 NOT_EXPORTED 仍能收到。 */
    @Suppress("DEPRECATION")
    private fun registerPermissionReceiver(
        receiver: BroadcastReceiver,
        filter: IntentFilter,
        handler: Handler,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(
                receiver,
                filter,
                null,
                handler,
                Context.RECEIVER_NOT_EXPORTED,
            )
        } else {
            context.registerReceiver(receiver, filter, null, handler)
        }
    }

    private companion object {
        const val ACTION_USB_PERMISSION = "com.huli.aisupass.vivowired.USB_ADB_PERMISSION"
        const val PERMISSION_REQUEST_CODE = 1001
        const val PERMISSION_TIMEOUT_MS = 30_000L
        const val FALLBACK_LABEL = "USB ADB 设备"

        /** 与 [UsbAdbSession] 内部约定的同一个标记。 */
        const val EXIT_MARKER = "__EXIT__="

        /** `FLAG_MUTABLE` 是 API 31 才有的常量，minSdk 30 上要分档。 */
        val MUTABLE_FLAG: Int =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
    }
}
