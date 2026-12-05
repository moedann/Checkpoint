package com.example.nanisini

/** 時間切れ・チェックポイントに戻る画面の文言と選択肢（D-011・D-013）。画面から分けてテストする。 */
object ExpirationChoices {
    val extensionMinutes = listOf(3, 5, 10)

    /** 戻る場所が未設定の時は「元の作業」と書く。検定名では補わない（D-031）。 */
    fun returnHeadline(place: String?): String {
        val p = place?.trim().orEmpty()
        return if (p.isEmpty()) "元の作業に戻る" else "${p}に戻る"
    }
}

/** 切替の確認（C-4、CP-05〜07）の文言。画面から分けてテストする。 */
object SwitchChoices {
    /** 残りは分に切り上げて「約N分」。1分を切ったら「1分未満」。 */
    fun remainingLabel(remainingMillis: Long): String {
        if (remainingMillis < 60_000L) return "1分未満"
        return "約${(remainingMillis + 59_999L) / 60_000L}分"
    }

    fun headline(appLabel: String): String = "${appLabel.ifBlank { "アプリ" }} を開きました"
}
