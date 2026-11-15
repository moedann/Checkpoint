package com.example.nanisini

/**
 * 確認画面（オーバーレイ）の色。Flutter の JourneyColors と同じ値（UI設計 v0.2 §3.1、D-016）。
 * 昼／夜は端末のダーク設定に追従する。Android の Color に依存しない（単体テストのため）。
 */
data class OverlayPalette(
    val paper: Int,
    val card: Int,
    val sand: Int,
    val ink: Int,
    val muted: Int,
    val verm: Int,
    val onVerm: Int,
    val moss: Int,
    val line: Int,
    val hair: Int,
) {
    companion object {
        val light = OverlayPalette(
            paper = 0xFFF4ECDC.toInt(), card = 0xFFFBF6EA.toInt(), sand = 0xFFE9DCC3.toInt(),
            ink = 0xFF1F2A2C.toInt(), muted = 0xFF62584A.toInt(), verm = 0xFFB23A12.toInt(),
            onVerm = 0xFFFFF8EC.toInt(), moss = 0xFF4A6A3A.toInt(), line = 0xFF8F7F62.toInt(), hair = 0xFFCDBFA2.toInt(),
        )
        val dark = OverlayPalette(
            paper = 0xFF131C1C.toInt(), card = 0xFF1C2827.toInt(), sand = 0xFF243231.toInt(),
            ink = 0xFFEFE6D4.toInt(), muted = 0xFFB5A994.toInt(), verm = 0xFFF2936B.toInt(),
            onVerm = 0xFF131C1C.toInt(), moss = 0xFF6F9160.toInt(), line = 0xFF5B6B66.toInt(), hair = 0xFF34443F.toInt(),
        )

        fun of(night: Boolean) = if (night) dark else light

        /** WCAG 2.x のコントラスト比。 */
        fun contrast(a: Int, b: Int): Double {
            fun lum(c: Int): Double {
                fun ch(v: Int): Double { val s = v / 255.0; return if (s <= 0.03928) s / 12.92 else Math.pow((s + 0.055) / 1.055, 2.4) }
                return 0.2126 * ch((c shr 16) and 0xFF) + 0.7152 * ch((c shr 8) and 0xFF) + 0.0722 * ch(c and 0xFF)
            }
            val (hi, lo) = listOf(lum(a), lum(b)).sortedDescending()
            return (hi + 0.05) / (lo + 0.05)
        }
    }
}
