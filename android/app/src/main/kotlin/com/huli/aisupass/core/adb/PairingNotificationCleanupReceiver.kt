package com.huli.aisupass.core.adb

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * 配对通知的进程外收尾。
 *
 * 通知由系统持有，进程被划掉后仍留在通知栏；`setTimeoutAfter` 在部分 ROM
 * （MIUI / HyperOS 已实测）上不生效，通知能挂几个小时。所以发布通知时用
 * [android.app.AlarmManager] 排了一个闹钟，到点由系统**直接拉起本接收器**，
 * 不需要进程活着——这是唯一能在进程之外撤销通知的手段。
 *
 * 显式 Intent 唤起，不注册 intent-filter，`exported=false` 挡住外部伪造。
 */
class PairingNotificationCleanupReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        // 两个来源：闹钟到点、通知上的「取消」按钮。两者都只需要把通知撤掉。
        Log.i(TAG, "cleanup requested (${intent.action}), cancelling leftover pairing notification")
        // 走到这里说明配对会话已经结束或进程是刚被拉起的，
        // 通知留着没有任何人能收尾，直接撤。
        PairingNotification(context).cancelStale()
    }

    private companion object {
        const val TAG = "PairingNotification"
    }
}
