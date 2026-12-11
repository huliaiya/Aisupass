package com.huli.aisupass.core.adb

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.drawable.Icon
import android.os.Build
import android.util.Log
import com.huli.aisupass.R

/**
 * 配对码输入通知。
 *
 * 存在的唯一理由：系统「使用配对码配对设备」对话框属于 Settings 页面，
 * 一旦把别的 App 切到前台（包括本 App）就会失效、配对码作废。所以输入框
 * 必须以**下拉通知栏**的方式呈现——通知栏是 SystemUI 的覆盖窗口，不改变
 * 前台 Activity，对话框始终存活。
 *
 * 输入走 [RemoteInput]（通知内联回复）：用户点通知上的按钮，直接在通知栏
 * 里输入 6 位码，全程不离开当前屏幕；配对地址与端口由 mDNS 自动发现，
 * 用户不需要抄 IP。
 *
 * 生命周期：**同一时间只允许一条配对通知**，重复 [show] 会先撤掉上一轮，
 * 避免用户把码输进了已经作废的会话。
 *
 * 通知带兜底超时（[INPUT_TIMEOUT_MS] / [CONNECT_TIMEOUT_MS]）：用户把 App
 * 从最近任务里划掉时进程会被直接杀掉，`finally` 里的 [dismiss] 根本没机会执行，
 * 而普通通知在进程死后仍由系统持有、`setOngoing(true)` 又不让用户划走——
 * 结果就是通知栏永远挂着一条「正在连接…」。
 *
 * 收尾走两道保险，缺一不可：
 * 1. 通知自身的 `setTimeoutAfter`——省事，但 MIUI / HyperOS 实测会忽略它，
 *    通知能挂几个小时（用户就是这么撞上的）；
 * 2. [scheduleCleanup] 排的 AlarmManager 闹钟——到点由系统拉起
 *    [PairingNotificationCleanupReceiver] 撤销通知，不要求进程存活。
 */
internal class PairingNotification(context: Context) {

    /**
     * 一律用 applicationContext。
     *
     * 配对时用户会切到系统设置去读码，此刻本 App 的 Activity 可能已经 stop；
     * 一旦 Activity 被系统回收，挂在它上面的 receiver 就跟着失效，用户提交的码
     * 会静默丢失、表现成「输入了没下文」。
     */
    private val context: Context = context.applicationContext

    /** 当前注册的输入接收器；撤通知时必须一起注销，否则会泄漏。 */
    private var receiver: BroadcastReceiver? = null

    /**
     * 本轮是否已收到配对码。只认第一份，避免重复提交把会话搅乱。
     *
     * 接收器在主线程，重置动作来自配对线程，必须 volatile 才能互相可见。
     */
    @Volatile
    private var received = false

    /**
     * 本轮通知的发布者。
     *
     * 留一份引用是为了在「发现端点」「收到码」这些异步节点上**就地**更新文案；
     * 每次都去 `getSystemService` 虽然也能拿到，但多一次系统调用没有意义。
     */
    private var manager: NotificationManager? = null

    /** 诊断：MIUI/HyperOS 的 RemoteInput 已知失效，先把机型与 ROM 记进日志。 */
    private val romLabel: String = runCatching {
        val props = Class.forName("android.os.SystemProperties")
        val get = props.getMethod("get", String::class.java)
        listOf("ro.miui.ui.version.name", "ro.mi.os.version.name", "ro.build.version.incremental")
            .mapNotNull { key -> (get.invoke(null, key) as? String)?.takeIf { it.isNotBlank() } }
            .joinToString("/")
    }.getOrDefault("")

    /**
     * 弹出配对码输入通知。
     *
     * @param onCode 用户提交配对码后的回调，已在主线程。
     * @return false 表示通知权限未授予、通知发不出去，调用方应按失败处理，
     *         否则 Dart 侧会一直轮询一个永远不会推进的会话。
     */
    fun show(onCode: (String) -> Unit): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager == null) {
            Log.w(TAG, "show: NotificationManager unavailable")
            return false
        }
        // Android 13+ 没有 POST_NOTIFICATIONS 时 notify() 会被静默丢弃，提前失败更好排查。
        if (!manager.areNotificationsEnabled()) {
            Log.w(TAG, "show: notifications disabled for this app")
            return false
        }

        ensureChannel(manager)
        logEnvironment(manager)
        dismiss()

        this.manager = manager
        received = false
        val filter = IntentFilter(ACTION_PAIR_CODE)
        val inputReceiver = object : BroadcastReceiver() {
            override fun onReceive(receiverContext: Context?, intent: Intent?) {
                // 诊断：正文点击与输入框回复共用一条广播，靠 source 区分。
                val source = intent?.getStringExtra(EXTRA_SOURCE) ?: SOURCE_REMOTE_INPUT
                val results = RemoteInput.getResultsFromIntent(intent)
                if (results == null) Log.w(TAG, "diag: tap source=$source without RemoteInput results")
                if (source == SOURCE_CONTENT_TAP) {
                    // action 点了没反应时，这条日志才能区分是 SystemUI 吞了还是广播链路断了。
                    Log.i(TAG, "diag: notification body tapped, broadcast channel alive")
                    return
                }
                val raw = results?.getCharSequence(KEY_CODE)?.toString().orEmpty()
                // 只打长度与数字个数，不打明文：既能看出「输入法塞了空格」，
                // 也不会把配对码留在日志里。
                Log.i(TAG, "reply received len=${raw.length} digits=${raw.count { it.isDigit() }}")

                // 系统配对码固定 6 位数字。部分输入法会带空格或连字符，先剔掉非数字；
                // 明显不合法就直接提示重输，别把废码送去跑一次注定失败的 SPAKE2 握手。
                val code = raw.filter { it.isDigit() }
                if (code.length != CODE_LENGTH) {
                    Log.w(TAG, "reply rejected: expected $CODE_LENGTH digits, got ${code.length}")
                    markCodeRejected()
                    return
                }
                if (received) {
                    Log.w(TAG, "reply ignored: code already accepted")
                    return
                }
                received = true
                // 先给出可见反馈：从提交到 TLS 握手结束原本完全静默，看起来就像没反应。
                markReceived()
                onCode(code)
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // PendingIntent 以本应用身份发送，SystemUI 只是触发者，所以 NOT_EXPORTED 收得到，
            // 同时也挡住外部 App 伪造配对码广播。
            context.registerReceiver(inputReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            context.registerReceiver(inputReceiver, filter)
        }
        receiver = inputReceiver

        val notification = buildNotification(
            context.getString(R.string.pairing_notification_text),
            withInput = true,
            timeoutMs = INPUT_TIMEOUT_MS,
            ongoing = true,
        )
        post(manager, notification, INPUT_TIMEOUT_MS, "show")
        Log.i(TAG, "pairing notification posted, active=${activeCount(manager)}")
        return true
    }

    /**
     * 组装通知。
     *
     * [withInput] 为 true 时挂上 RemoteInput 输入入口；提交过配对码之后必须去掉，
     * 否则用户可能把第二个码输进一个已经开始握手的会话。
     *
     * [timeoutMs] 是进程被杀的兜底：系统按发布时刻计时，到点自动撤掉这条通知。
     * 每次重发（发现端点、码被拒等）都会重新计时，也就是用户还在操作时不会提前消失。
     *
     * [ongoing] 只在等码阶段为 true：那时误划会丢掉唯一的输入入口。连接阶段的
     * 通知没有输入入口，允许用户自己划掉比留着一条无人收尾的常驻通知更好。
     */
    private fun buildNotification(
        text: String,
        withInput: Boolean,
        timeoutMs: Long,
        ongoing: Boolean,
        withCancel: Boolean = false,
    ): Notification {
        val builder = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentTitle(context.getString(R.string.pairing_notification_title))
            .setContentText(text)
            // 展开后才能看到完整操作说明；RemoteInput 的输入框在收起态也能点开。
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setOngoing(ongoing)
            .setAutoCancel(false)
            // 第一道兜底，详见类注释。
            .setTimeoutAfter(timeoutMs)
            // 只改文案时不要再次振动或发声，也尽量别打断已经展开的输入框。
            .setOnlyAlertOnce(true)
            // 诊断用：正文点击只回报日志，不切前台，避免打乱配对流程。
            .setContentIntent(buildProbeIntent())
        if (withInput) builder.addAction(buildInputAction())
        // 连接阶段再给一个显式的「取消」：用户就是被一条划不掉的僵尸通知卡过，
        // 不该要求他去翻系统设置关通知。点一下直接撤掉。
        if (withCancel) builder.addAction(buildCancelAction())
        return builder.build()
    }

    /** 「取消」按钮：走 [PairingNotificationCleanupReceiver] 的撤销广播，与闹钟共用一条路径。 */
    private fun buildCancelAction(): Notification.Action = Notification.Action.Builder(
        Icon.createWithResource(context, android.R.drawable.ic_menu_close_clear_cancel),
        context.getString(R.string.pairing_notification_cancel),
        PendingIntent.getBroadcast(
            context,
            CANCEL_REQUEST_CODE,
            Intent(context, PairingNotificationCleanupReceiver::class.java)
                .setAction(ACTION_CLEANUP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        ),
    ).build()

    /** 诊断：正文点击探针，与输入框广播分开 requestCode，互不覆盖。 */
    private fun buildProbeIntent(): PendingIntent = PendingIntent.getBroadcast(
        context,
        PROBE_REQUEST_CODE,
        Intent(ACTION_PAIR_CODE)
            .setPackage(context.packageName)
            .putExtra(EXTRA_SOURCE, SOURCE_CONTENT_TAP),
        PENDING_FLAGS,
    )

    /** 诊断：把机型、ROM、渠道重要性一次性打全，是 MIUI 还是我们自己的问题一眼可辨。 */
    private fun logEnvironment(manager: NotificationManager) {
        val channel = manager.getNotificationChannel(CHANNEL_ID)
        Log.i(
            TAG,
            "diag: sdk=${Build.VERSION.SDK_INT} brand=${Build.BRAND} model=${Build.MODEL} " +
                "rom=$romLabel notifEnabled=${manager.areNotificationsEnabled()} " +
                "channelImportance=${channel?.importance} channelSound=${channel?.sound}",
        )
    }

    /** 诊断：确认通知里确实挂上了 RemoteInput，以及本次重发是否在做无谓刷新。 */
    private fun logNotification(notification: Notification, reason: String) {
        val actions = notification.actions?.size ?: 0
        val remoteInputs = notification.actions?.sumOf { it.remoteInputs?.size ?: 0 } ?: 0
        Log.i(
            TAG,
            "diag: notify($reason) actions=$actions remoteInputs=$remoteInputs " +
                "ongoing=${notification.flags and Notification.FLAG_ONGOING_EVENT != 0}",
        )
    }

    /**
     * 发通知，并排一道进程外的撤销闹钟。
     *
     * 所有 `notify` 必须走这里：`setTimeoutAfter` 在 MIUI / HyperOS 上被忽略（用户实测
     * 通知挂了四个多小时），只能自己排闹钟。
     */
    private fun post(
        manager: NotificationManager,
        notification: Notification,
        timeoutMs: Long,
        reason: String,
    ) {
        logNotification(notification, reason)
        manager.notify(NOTIFICATION_ID, notification)
        scheduleCleanup(timeoutMs)
    }

    /**
     * 排一个到点撤销通知的闹钟。
     *
     * 用 `setAndAllowWhileIdle` 而不是精确闹钟：后者要 `SCHEDULE_EXACT_ALARM`
     * 特殊权限（Android 13+ 默认拒绝），为一个几十秒后就要失效的通知去要权限
     * 不值得。非精确闹钟在屏亮时基本准时，doze 下可能晚几分钟，但一定会来。
     *
     * 同一个 [CLEANUP_REQUEST_CODE] + `FLAG_UPDATE_CURRENT`，每次重发只是把已有的
     * 那个闹钟往后推，不会堆出一串。
     */
    private fun scheduleCleanup(timeoutMs: Long) {
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        val triggerAt = System.currentTimeMillis() + timeoutMs
        runCatching {
            // 有精确闹钟权限就用精确的（准时得多）；没有就退到 allow-while-idle，
            // 屏亮时基本准时，doze 下可能晚几分钟，但一定会来。
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarm.canScheduleExactAlarms()
            if (exact) {
                alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, cleanupIntent())
            } else {
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, cleanupIntent())
            }
            Log.i(TAG, "cleanup alarm scheduled in ${timeoutMs}ms exact=$exact")
        }.onFailure { Log.w(TAG, "scheduleCleanup failed: ${it.message}") }
    }

    /** 会话已经自行收尾，撤销闹钟就没必要再拉起进程了。 */
    private fun cancelCleanup() {
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        runCatching { alarm.cancel(cleanupIntent()) }
    }

    private fun cleanupIntent(): PendingIntent = PendingIntent.getBroadcast(
        context,
        CLEANUP_REQUEST_CODE,
        Intent(context, PairingNotificationCleanupReceiver::class.java)
            .setAction(ACTION_CLEANUP),
        // 闹钟要在进程死后的新进程里重建，只能是 IMMUTABLE。
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** `activeNotifications` 在部分 ROM 上会抛异常或返回空，仅用于日志。 */
    private fun activeCount(manager: NotificationManager): Int =
        runCatching { manager.activeNotifications?.size ?: 0 }.getOrDefault(-1)

    /**
     * 输入入口。
     *
     * 每次都用同一个 [REQUEST_CODE] + `FLAG_UPDATE_CURRENT`，反复重建也不会留下
     * 多个 PendingIntent；`FLAG_MUTABLE` 是 RemoteInput 回填结果的硬性要求。
     */
    private fun buildInputAction(): Notification.Action {
        val remoteInput = RemoteInput.Builder(KEY_CODE)
            .setLabel(context.getString(R.string.pairing_notification_hint))
            .setAllowFreeFormInput(true)
            .build()
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            Intent(ACTION_PAIR_CODE).setPackage(context.packageName),
            PENDING_FLAGS,
        )
        return Notification.Action.Builder(
            Icon.createWithResource(context, android.R.drawable.ic_menu_send),
            context.getString(R.string.pairing_notification_action),
            pendingIntent,
        ).addRemoteInput(remoteInput).build()
    }

    /**
     * 已发现配对端点：只改文案，**输入入口必须保留**——用户还没输码。
     *
     * 用户看到「已找到设备」才知道 mDNS 那一路是通的，出了问题也知道该看哪一步。
     */
    fun markDeviceFound() {
        val manager = manager ?: return
        if (received) return
        Log.i(TAG, "markDeviceFound")
        runCatching {
            val notification = buildNotification(
                context.getString(R.string.pairing_notification_device_found),
                withInput = true,
                timeoutMs = INPUT_TIMEOUT_MS,
                ongoing = true,
            )
            post(manager, notification, INPUT_TIMEOUT_MS, "deviceFound")
        }
    }

    /**
     * 收到的回复里没有配对码：改文案并保留输入入口，让用户能立刻重输。
     *
     * 静默 return 会让用户对着一条毫无变化的通知等满五分钟，是本流程最典型的
     * 「输入了没下文」。
     */
    private fun markCodeRejected() {
        val manager = manager ?: return
        Log.w(TAG, "markCodeRejected: keeping input entry for retry")
        runCatching {
            val notification = buildNotification(
                context.getString(R.string.pairing_notification_empty_code),
                withInput = true,
                timeoutMs = INPUT_TIMEOUT_MS,
                ongoing = true,
            )
            post(manager, notification, INPUT_TIMEOUT_MS, "codeRejected")
        }
    }

    /**
     * 提交配对码后把通知切成「正在连接」，并去掉输入入口。
     *
     * 保留同一条通知（同一 ID 覆盖）而不是撤掉：从提交到 TLS 握手结束可能持续十几秒，
     * 通知消失会让用户以为流程已经结束，而它其实还在跑。
     *
     * 这一段可划掉、且只活 [CONNECT_TIMEOUT_MS]：握手早该结束了，通知还挂着说明
     * 会话已经死在某个角落（典型是用户把 App 从最近任务里划掉）。
     */
    private fun markReceived() {
        val manager = manager ?: return
        Log.i(TAG, "markReceived: switching to connecting")
        runCatching {
            val notification = buildNotification(
                context.getString(R.string.pairing_notification_received),
                withInput = false,
                timeoutMs = CONNECT_TIMEOUT_MS,
                ongoing = false,
                withCancel = true,
            )
            post(manager, notification, CONNECT_TIMEOUT_MS, "received")
        }
    }

    /**
     * 配对服务已消失（系统「使用配对码配对设备」对话框被关闭）。
     *
     * 对话框一关，`_adb-tls-pairing._tcp` 就不再广播，之前那串配对码也随端口一起作废。
     * 因此这里必须把输入入口恢复出来、并把话说明白；若继续拿旧端口去握手，
     * 只会得到 ECONNREFUSED，用户看到的就是「输入了没下文」。
     */
    fun markPairingDialogClosed() {
        val manager = manager ?: return
        Log.w(TAG, "markPairingDialogClosed: restoring input entry for retry")
        // 允许用户重新提交：上一份码已经作废，不能被「只认第一份」挡住。
        received = false
        runCatching {
            val notification = buildNotification(
                context.getString(R.string.pairing_notification_dialog_closed),
                withInput = true,
                timeoutMs = INPUT_TIMEOUT_MS,
                ongoing = true,
            )
            post(manager, notification, INPUT_TIMEOUT_MS, "dialogClosed")
        }
    }

    /** 撤通知并注销接收器；配对成功、失败、超时、页面销毁都要调用。 */
    fun dismiss() {
        if (receiver != null || manager != null) Log.i(TAG, "dismiss")
        receiver?.let { runCatching { context.unregisterReceiver(it) } }
        receiver = null
        manager = null
        // 通知已经没人要了，别让闹钟到点再把进程拉起来跑一趟。
        cancelCleanup()
        runCatching {
            context.getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_ID)
        }
    }

    /**
     * 清掉上一条可能残留的配对通知。
     *
     * 进程重建时调用：进程既然重新起来了，上一轮配对会话必然已经随旧进程一起死掉，
     * 但通知是系统持有的、不会跟着进程走。用户把 App 从最近任务里划掉后重开，
     * 靠这一步能让通知马上消失，不必等兜底超时到期。
     *
     * **无条件 `cancel`**：不先查 `activeNotifications`。那个 API 在 MIUI / HyperOS
     * 上经常返回空数组，拿它做前置判断等于什么都没做——上一版就是这么漏掉的。
     * `cancel` 一个不存在的通知是无害的 no-op。
     */
    fun cancelStale() {
        runCatching {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            Log.i(TAG, "cancelStale: cancelling (active=${activeCount(manager)})")
            manager.cancel(NOTIFICATION_ID)
        }.onFailure { Log.w(TAG, "cancelStale failed: ${it.message}") }
        // 残留的闹钟也一并清掉：它服务的那条通知已经没了。
        cancelCleanup()
    }

    private fun ensureChannel(manager: NotificationManager) {
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.pairing_channel_name),
                // 用 DEFAULT 而非 LOW：LOW 渠道在部分 ROM 上会被折叠成静默行，
                // 用户看不到「输入配对码」按钮，又只能切回 App，那这套设计就白做了。
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = context.getString(R.string.pairing_channel_description)
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            },
        )
    }

    private companion object {
        const val TAG = "PairingNotification"
        const val CHANNEL_ID = "adb_pairing"
        const val NOTIFICATION_ID = 0x5041
        const val ACTION_PAIR_CODE = "com.huli.aisupass.action.PAIR_CODE"
        const val KEY_CODE = "pairing_code"
        const val REQUEST_CODE = 0x5042

        /** 诊断：区分「输入框回复」与「正文探针」。 */
        const val EXTRA_SOURCE = "pairing_source"
        const val SOURCE_REMOTE_INPUT = "remote_input"
        const val SOURCE_CONTENT_TAP = "content_tap"
        const val PROBE_REQUEST_CODE = 0x5043

        /** 撤销闹钟的 requestCode / action，与输入广播分开，互不覆盖。 */
        const val CLEANUP_REQUEST_CODE = 0x5044
        const val ACTION_CLEANUP = "com.huli.aisupass.action.PAIR_CODE_CLEANUP"

        /** 通知上的「取消」按钮，与闹钟分开 requestCode，否则两者会互相覆盖。 */
        const val CANCEL_REQUEST_CODE = 0x5045

        /** 系统配对码固定 6 位数字，长度不符直接判为输错。 */
        const val CODE_LENGTH = 6

        /**
         * 等码阶段的兜底超时，与配对会话自身的等码上限（5 分钟）对齐。
         *
         * 进程活着时会话超时会走 [dismiss]；进程被划掉后没人收尾，只能靠这个
         * 时间让系统替我们撤掉通知。重发通知会重新计时，用户还在操作时不会提前消失。
         */
        const val INPUT_TIMEOUT_MS = 5 * 60_000L

        /**
         * 连接阶段的兜底超时。
         *
         * TLS 握手十几秒就该结束，给 60 秒余量；超过还挂着说明会话已经没了。
         */
        const val CONNECT_TIMEOUT_MS = 60_000L

        /** RemoteInput 需要 SystemUI 把结果回填进 PendingIntent，所以必须 mutable。 */
        val PENDING_FLAGS: Int = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE
            } else {
                0
            }
    }
}
