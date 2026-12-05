package com.example.nanisini

import android.view.accessibility.AccessibilityEvent

/**
 * 前面のアプリが変わったとみなすイベントだけを通す（実機確認 2026-11-17 の指摘3）。
 *
 * typeWindowsChanged は、小さい画面（ピクチャー・イン・ピクチャー）の出入りや移動、どの窓が前面かに関係しない変化でも届く。
 * これを前面の切り替わりと扱うと、HOME へ戻った後も YouTube の小さい画面のせいで
 * 「YouTube を開いた」と判断し、開く前の1問がもう一度出てしまう。
 * Android に依存する値は定数だけ（単体テストのため数値で持つ）。
 */
object ForegroundEventFilter {
    private const val WINDOWS_CHANGE_REMOVED = 0x00000002
    private const val WINDOWS_CHANGE_FOCUSED = 0x00000040
    private const val WINDOWS_CHANGE_ACTIVE = 0x00000080
    private const val WINDOWS_CHANGE_PIP = 0x00000400

    fun accept(eventType: Int, windowChanges: Int): Boolean = when (eventType) {
        AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> true
        AccessibilityEvent.TYPE_WINDOWS_CHANGED ->
            // 窓が消えた知らせ（最近使ったアプリでスワイプして閉じた時など）は、その窓のアプリ名で届くので開いたとみなさない（2026-11-20 実機）
            windowChanges and WINDOWS_CHANGE_PIP == 0 &&
                windowChanges and WINDOWS_CHANGE_REMOVED == 0 &&
                windowChanges and (WINDOWS_CHANGE_ACTIVE or WINDOWS_CHANGE_FOCUSED) != 0
        else -> false
    }
}

/** 前面と知らされたアプリと、実際に操作できる窓のアプリが食い違う時は開いたとみなさない。自分の重ね表示が前面の時は判断しない。 */
object ActiveWindowCheck {
    fun contradicts(candidate: String, activeWindowPackage: String?, ownPackage: String): Boolean =
        !activeWindowPackage.isNullOrBlank() && activeWindowPackage != candidate && activeWindowPackage != ownPackage
}
