package com.huli.aisupass

import android.os.Bundle
import com.huli.aisupass.core.adb.PairingNotification
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 每个进程只清一次。
        //
        // 用户从最近任务里划掉应用时进程是被直接 kill 的，onDestroy / finally 都不执行，
        // 通知却留在通知栏；而通知自身的 setTimeoutAfter 在 MIUI / HyperOS 上会被忽略。
        // 所以「启动即清」是用户回到应用时唯一的即时兜底——放在这里而不是等 Dart 侧
        // 触发某个原生调用，因为用户可能只是想关掉这条通知，不会进任何功能页。
        //
        // 必须限一次：Activity 可能因配置变更重建，而配对进行中用户正停在系统设置里，
        // 那时把通知撤了，他刚输的码就无处可去。
        if (!staleCleaned) {
            staleCleaned = true
            PairingNotification(this).cancelStale()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NativeProvider.registerAll(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        // 只在真正退出时释放。配置变更或系统回收导致的销毁要保留会话：
        // 配对期间用户往往正停在系统设置里，此时把通知和接收器拆掉，
        // 他提交的配对码就无处可去。
        if (isFinishing) NativeProvider.dispose()
        super.onDestroy()
    }

    private companion object {
        /** 进程级标记：本次进程是否已经清过残留通知。 */
        @Volatile
        var staleCleaned = false
    }
}
