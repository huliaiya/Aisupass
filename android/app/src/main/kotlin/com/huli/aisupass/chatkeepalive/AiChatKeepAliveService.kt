package com.huli.aisupass.chatkeepalive

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import com.huli.aisupass.MainActivity

/**
 * AI 对话期间的前台保活服务。
 *
 * 流式请求期间把应用切到后台会被系统省电策略冻结进程、掐断长连接（表现为
 * `Failed host lookup`）。前台服务 + PARTIAL_WAKE_LOCK 让进程在后台继续跑，
 * 通知是代价：用户能看见、能点回应用，也知道是谁在耗电。
 *
 * 服务的启停由 [ChatKeepAliveBridge] 通过 start/stopService 控制；
 * 是否已在运行以系统为准（[isChatKeepAliveRunning]），Flutter 侧状态可能与系统不同步，
 * 所以这里每次都重新比对，而不是信一个本地布尔值。
 */
internal class AiChatKeepAliveService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
        wakeLock = acquireWakeLock()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // 重复 start 时系统只回调 onStartCommand，不会重建服务；
        // 这里重新 acquire 前先确保持有，避免竞态下锁被提前 release 后没人补上。
        if (wakeLock == null) wakeLock = acquireWakeLock()
        // Android 14+ 声明了 foregroundServiceType 就必须走带 type 的重载，
        // 否则系统抛 MissingForegroundServiceTypeException，服务起不来。
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                buildNotification(),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
            )
        } else {
            startForeground(NOTIFICATION_ID, buildNotification())
        }
        // 被系统杀掉后不自动重建：对话结束本该释放，自动重启只会挂一条空通知。
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        // 服务销毁时锁一定要放开，否则 CPU 会被一直按住直到超时。
        releaseWakeLock()
        super.onDestroy()
    }

    private fun acquireWakeLock(): PowerManager.WakeLock? {
        val manager = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return null
        // 带超时 acquire：即使 release 因进程异常没走到，10 分钟后系统也会自动放开，
        // 不会把设备 CPU 永久按住。
        return manager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
            setReferenceCounted(false)
            acquire(WAKE_LOCK_TIMEOUT_MS)
        }
    }

    private fun releaseWakeLock() {
        wakeLock?.let { lock ->
            // 用 isHeld 兜底：超时自动释放后再调 release 会抛异常，
            // 服务销毁路径上不能因为一次重复释放就崩。
            if (lock.isHeld) lock.release()
        }
        wakeLock = null
    }

    private fun createChannel() {
        // 通知渠道只在 Android 8+ 存在，且创建多次是幂等的。
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                setDescription(CHANNEL_DESCRIPTION)
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            },
        )
    }

    private fun buildNotification(): Notification {
        // 点击通知回到应用主界面：用户看到通知时最可能想做的就是这个。
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_upload)
            .setContentTitle(NOTIFICATION_TITLE)
            .setContentText(NOTIFICATION_TEXT)
            .setContentIntent(pendingIntent)
            // ongoing：对话进行中不该被用户随手划掉，否则保活静默失效、
            // 用户只看到请求被截断却不知道为什么。
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .build()
    }

    private companion object {
        const val CHANNEL_ID = "aisupass_chat_keepalive"
        // 通知是原生侧文案，直接写中文，不引入多语言资源。
        const val CHANNEL_NAME = "AI 对话保活"
        const val CHANNEL_DESCRIPTION = "AI 对话进行中保持后台运行"
        const val NOTIFICATION_TITLE = "AI 对话进行中"
        const val NOTIFICATION_TEXT = "保持会话在后台运行，点此返回"
        const val NOTIFICATION_ID = 0x4B45
        const val REQUEST_CODE = 0x4B46
        const val WAKE_LOCK_TAG = "aisupass:aichat"
        const val WAKE_LOCK_TIMEOUT_MS = 10 * 60 * 1000L
    }
}

/** 查询系统里是否已有本服务实例，供 Bridge 幂等判断，避免重复 start。 */
internal fun isChatKeepAliveRunning(context: Context): Boolean {
    val manager = context.getSystemService(Context.ACTIVITY_SERVICE)
        as? android.app.ActivityManager ?: return false
    // getRunningServices 在高版本只返回本进程的服务，正好够用：
    // 我们要防的是自己重复启动，不是去探测别人的服务。
    return manager.getRunningServices(Int.MAX_VALUE)
        .any { it.service.className == AiChatKeepAliveService::class.java.name }
}
