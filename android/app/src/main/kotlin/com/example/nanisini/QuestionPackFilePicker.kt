package com.example.nanisini

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream

/**
 * 問題集ファイルの選択（TASK-005）。Android の標準のファイル選択（Storage Access Framework）を使い、
 * 新しい権限は要らない。選んだファイルだけを読み、容量の上限を超えたら読むのをやめる。
 * 文字コードの確認と形式の検証は Dart 側（問題エンジン）が行う。
 */
class QuestionPackFilePicker(private val activity: Activity) {
    companion object {
        const val REQUEST_CODE = 4107
        private val MIME_TYPES = arrayOf("application/json", "text/plain", "application/octet-stream", "text/json")

        /** 上限を超えたら null。上限ちょうどまでは読む。 */
        fun readBounded(input: InputStream, maxBytes: Int): ByteArray? {
            val out = java.io.ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                if (out.size() + n > maxBytes) return null
                out.write(buffer, 0, n)
            }
            return out.toByteArray()
        }
    }

    private var pending: MethodChannel.Result? = null
    private var maxBytes = 0

    fun pick(maxBytes: Int, result: MethodChannel.Result) {
        if (pending != null) { result.error("busy", "ファイルを選んでいる途中です", null); return }
        pending = result
        this.maxBytes = maxBytes
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, MIME_TYPES)
        }
        try {
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (e: Exception) {
            pending = null
            result.error("no_picker", "ファイルを選ぶ画面を開けませんでした", null)
        }
    }

    /** MainActivity.onActivityResult から呼ぶ。この要求なら true。 */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { result.success(null); return true }
        Thread {
            val response = runCatching { read(uri) }
            activity.runOnUiThread {
                response.fold(
                    onSuccess = { it?.let(result::success) ?: result.error("too_large", "ファイルが大きすぎます", null) },
                    onFailure = { result.error("read_failed", "ファイルを読めませんでした", null) },
                )
            }
        }.start()
        return true
    }

    private fun read(uri: Uri): Map<String, Any?>? {
        val resolver = activity.contentResolver
        val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        }
        val stream = resolver.openInputStream(uri) ?: throw IllegalStateException("no stream")
        val bytes = stream.use { readBounded(it, maxBytes) } ?: return null
        return mapOf("name" to name, "bytes" to bytes)
    }
}
