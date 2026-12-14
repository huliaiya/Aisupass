package com.huli.aisupass.chatkeepalive

import android.content.Context
import android.content.Intent
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * AI 对话保活的 MethodChannel 桥接层。
 *
 * Flutter 在对话开始前调 acquire、结束（或异常）时调 release。
 * 所有异常都转成 Flutter 错误返回，不让 Kotlin 异常穿到引擎线程——
 * 穿过去的表现是通道永久挂起，Dart 侧永远等不到回调。
 */
internal class ChatKeepAliveBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL).apply {
        setMethodCallHandler(this@ChatKeepAliveBridge)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "acquire" -> result.success(acquire())
            "release" -> result.success(release())
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        // 只解绑 handler，不停服务：服务生命周期跟着对话框走，
        // 而 Activity 配置变更（如旋转）也会走到 dispose，那时对话还在进行。
        channel.setMethodCallHandler(null)
    }

    private fun acquire(): Map<String, Any?> {
        // 幂等：系统里已有实例就不再 start，避免重复通知和重复 acquire WakeLock。
        if (isChatKeepAliveRunning(context)) {
            return mapOf("success" to true)
        }
        val intent = Intent(context, AiChatKeepAliveService::class.java)
        return try {
            // Android 8+ 后台启动前台服务必须用 startForegroundService，
            // 否则抛 IllegalStateException；从 Flutter 前台 acquire 通常没这个问题，
            // 但仍要兜住 ROM 差异导致的失败。
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            mapOf("success" to true)
        } catch (error: Throwable) {
            // 失败返回 reason 而不是抛异常：Dart 侧据此决定是降级继续请求还是提示用户。
            mapOf(
                "success" to false,
                "reason" to (error.message ?: error.javaClass.simpleName),
            )
        }
    }

    private fun release(): Map<String, Any> = try {
        context.stopService(Intent(context, AiChatKeepAliveService::class.java))
        // stopService 对「未启动」返回 false，这是无害的 no-op，不算失败。
        mapOf("success" to true)
    } catch (_: Throwable) {
        // 契约里 release 只有 success 字段；停止失败也按 no-op 处理，
        // 让调用方不必区分「没启动」和「停不掉」。
        mapOf("success" to false)
    }

    private companion object {
        const val CHANNEL = "aisupass/chat_keepalive"
    }
}
