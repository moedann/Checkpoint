package com.example.nanisini

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * 開く前の1問を、取り込んだ問題集（6方式）で解く全画面（TASK-006、D-049）。
 *
 * オーバーレイ（Kotlin）では表・並べ替えなどを描けないため、Flutter の回答画面を独立した画面で開く。
 * 別のタスクで開き、最近の一覧に残さない。終わったら閉じ、下にある対象アプリへ戻る。
 */
class GateActivity : FlutterActivity() {
    private lateinit var bridge: FlutterBridge
    private var finishedByChoice = false

    override fun getInitialRoute(): String = ROUTE

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = FlutterBridge(this, NativeSettingsRepository(applicationContext))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME).setMethodCallHandler(bridge)
    }

    /** Flutter から選択を受けた時。 */
    fun finishWith(action: String) {
        finishedByChoice = true
        AppDetectionAccessibilityService.current()?.onGateFinished(action)
        finish()
    }

    override fun onDestroy() {
        // 戻るキー・HOME などで選ばずに閉じた時は、開く前の流れ（目的と時間）に戻す
        if (!finishedByChoice && isFinishing) AppDetectionAccessibilityService.current()?.onGateFinished(GATE_ABANDONED)
        super.onDestroy()
    }

    companion object {
        const val ROUTE = "/gate"
        const val GATE_ABANDONED = "abandoned"
        private const val CHANNEL_NAME = "nanishini/bridge"

        fun intent(context: android.content.Context): Intent = Intent(context, GateActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
    }
}
