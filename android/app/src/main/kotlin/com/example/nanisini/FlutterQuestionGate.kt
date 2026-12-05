package com.example.nanisini

import android.content.Context
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * ゲートで新形式の問題（JSON v2）を表示する。
 * 表示と採点はDart（lib/question_pack/gate_app.dart、エントリーポイント questionGateMain）が行い、
 * ここはFlutterEngineとオーバーレイの窓の管理、結果の受け渡しだけを担う。
 *
 * 失敗してもアプリを使えなくしない：エンジンの初期化失敗・応答なし・Dart側の失敗は onError で知らせ、
 * 呼び出し側が「問題を表示できませんでした」から先へ進めるようにする。
 */
class FlutterQuestionGate(
    private val context: Context,
    private val overlayController: OverlayController,
) {
    private val handler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private var request: Request? = null
    private var view: FlutterView? = null

    /** 直近の失敗理由（表示できなかったときに画面へ出す）。 */
    var lastError: String? = null
        private set

    private class Request(
        val args: Map<String, Any?>,
        val onResults: (String, Map<String, String>) -> Unit,
        /** このあとの選択（use／study／skip、D-018・D-040）。 */
        val onDone: (String) -> Unit,
        val onError: (String) -> Unit,
        var sent: Boolean = false,
    )

    /**
     * 1つの出題単位を表示する。表示を始められなければ false（このとき onError は呼ばない）。
     * 解答と答え合わせ、このあとの選択が終わると onResults → onDone（選択）の順に呼ぶ。
     */
    fun show(
        payload: String,
        purposeText: String,
        appLabel: String,
        finishLabel: String,
        onResults: (String, Map<String, String>) -> Unit,
        onDone: (String) -> Unit,
        onError: (String) -> Unit,
    ): Boolean {
        cancelCurrent()
        val engine = ensureEngine() ?: return false
        val flutterView = view ?: FlutterView(context, FlutterTextureView(context)).apply {
            // 起動中に白く光らないよう、アプリの紙の色にする（新UI）
            setBackgroundColor(OverlayPalette.of(night(context)).paper)
            isFocusable = true
            isFocusableInTouchMode = true
        }.also { view = it }
        flutterView.attachToFlutterEngine(engine)
        engine.lifecycleChannel.appIsResumed()
        if (!overlayController.showHostedStartOverlay(flutterView)) {
            detach()
            return false
        }
        request = Request(
            mapOf("payload" to payload, "purposeText" to purposeText, "appLabel" to appLabel, "finishLabel" to finishLabel),
            onResults, onDone, onError,
        )
        sendIfReady()
        // エンジンの初回起動（特にデバッグ版）は時間がかかるので、準備前は長めに待つ。
        handler.postDelayed(timeout, if (ready) SHOW_TIMEOUT_MS else BOOT_TIMEOUT_MS)
        return true
    }

    /** 最初のゲートで待たせないよう、エンジンを先に起動しておく。失敗してもゲート時に再試行する。 */
    fun prewarm() {
        ensureEngine()
    }

    /** 表示中の単位を結果なしで閉じる（オーバーレイ全体を閉じるときなど）。 */
    fun cancelCurrent() {
        handler.removeCallbacks(timeout)
        if (request != null) {
            request = null
            detach()
        }
    }

    private val timeout = Runnable {
        val r = request ?: return@Runnable
        if (!r.sent) fail(if (ready) "ゲート画面が応答しませんでした" else "ゲート画面の起動が間に合いませんでした")
    }

    private fun ensureEngine(): FlutterEngine? {
        engine?.let { return it }
        return runCatching {
            val loader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) {
                loader.startInitialization(context.applicationContext)
                loader.ensureInitializationComplete(context.applicationContext, null)
            }
            val created = FlutterEngine(context.applicationContext)
            val ch = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL_NAME)
            ch.setMethodCallHandler(::onDartCall)
            created.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRYPOINT),
            )
            channel = ch
            engine = created
            created
        }.onFailure { Log.e(TAG, "engine init failed", it); lastError = "エンジンを起動できませんでした（${it.javaClass.simpleName}）" }.getOrNull()
    }

    private fun onDartCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ready" -> {
                ready = true
                result.success(null)
                sendIfReady()
            }
            "completed" -> {
                result.success(null)
                val r = request ?: return
                val packId = call.argument<String>("packId").orEmpty()
                val outcomes = call.argument<Map<String, String>>("outcomes").orEmpty()
                handler.removeCallbacks(timeout)
                request = null
                detach()
                r.onResults(packId, outcomes)
                r.onDone(call.argument<String>("action") ?: "use")
            }
            "failed" -> {
                result.success(null)
                fail(call.argument<String>("message") ?: "問題を表示できませんでした")
            }
            else -> result.notImplemented()
        }
    }

    private fun sendIfReady() {
        val r = request ?: return
        val ch = channel ?: return
        if (!ready || r.sent) return
        ch.invokeMethod("show", r.args, object : MethodChannel.Result {
            override fun success(value: Any?) {
                if (request === r) {
                    if (value == true) { r.sent = true; handler.removeCallbacks(timeout) } else fail("問題を読み込めませんでした")
                }
            }
            override fun error(code: String, message: String?, details: Any?) { if (request === r) fail(message ?: code) }
            override fun notImplemented() { if (request === r) fail("ゲート画面が準備できていません") }
        })
    }

    private fun fail(message: String) {
        val r = request ?: return
        Log.w(TAG, "gate failed: $message")
        lastError = message
        handler.removeCallbacks(timeout)
        request = null
        detach()
        r.onError(message)
    }

    private fun detach() {
        val v = view ?: return
        overlayController.dismissHostedStartOverlay(v)
        if (v.isAttachedToFlutterEngine) v.detachFromFlutterEngine()
        engine?.lifecycleChannel?.appIsPaused()
    }

    private companion object {
        const val TAG = "FlutterQuestionGate"
        const val CHANNEL_NAME = "nanishini/gate"
        const val ENTRYPOINT = "questionGateMain"
        const val SHOW_TIMEOUT_MS = 6_000L
        const val BOOT_TIMEOUT_MS = 20_000L
    }
}

private fun night(context: Context): Boolean =
    (context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) == android.content.res.Configuration.UI_MODE_NIGHT_YES
