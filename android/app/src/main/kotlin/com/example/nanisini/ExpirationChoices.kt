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
