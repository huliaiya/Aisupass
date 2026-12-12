package com.huli.aisupass.vivowired

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * vivo / iQOO 有线提权的桥接层。
 *
 * 走裸 `MethodChannel` 而不是 Pigeon：这条链路的接口只有「列出设备 / 申请权限 /
 * 跑一段 shell」三个动作，为了它引入一套生成代码不划算，而且当前环境里 Pigeon
 * 生成器跑不出文件。
 *
 * 通道上的每个方法都必须自己把异常转成 Flutter 错误，不要让 Kotlin 异常穿到
 * 引擎线程——穿过去的表现是通道永久挂起，用户看到的是转圈不停。
 */
internal class VivoWiredBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL).apply {
        setMethodCallHandler(this@VivoWiredBridge)
    }

    private val device = VivoWiredDevice(context.applicationContext)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "listDevices" -> result.success(device.listCandidates().map { it.toMap() })
                "requestPermission" -> {
                    val id = call.argument<Int>("deviceId")
                    if (id == null) {
                        result.error("badArgs", "deviceId is required", null)
                        return
                    }
                    result.success(device.requestPermissionById(id))
                }
                "runShell" -> {
                    val id = call.argument<Int>("deviceId")
                    val command = call.argument<String>("command")
                    val timeoutMs = call.argument<Int>("timeoutMs") ?: DEFAULT_TIMEOUT_MS
                    if (id == null || command == null) {
                        result.error("badArgs", "deviceId and command are required", null)
                        return
                    }
                    result.success(device.runShell(id, command, timeoutMs))
                }
                else -> result.notImplemented()
            }
        } catch (error: Throwable) {
            result.error("vivoWired", error.message ?: error.javaClass.simpleName, null)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        device.close()
    }

    private fun WiredDeviceInfo.toMap(): Map<String, Any?> = mapOf(
        "deviceId" to deviceId,
        "label" to label,
        "vendorId" to vendorId,
        "productId" to productId,
        "hasPermission" to hasPermission,
    )

    private companion object {
        const val CHANNEL = "aisupass/vivo_wired"

        /** 默认命令超时：有线链路比无线稳，但仍要有上限。 */
        const val DEFAULT_TIMEOUT_MS = 120_000
    }
}
