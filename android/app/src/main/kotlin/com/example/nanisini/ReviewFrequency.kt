package com.example.nanisini

/**
 * 開く前の1問の頻度（UI設計 v0.2 §4.8、D-021）。既定は30分に1回まで。
 * 問題集が無い・使える問題が無い時は、頻度にかかわらず出さない（呼び出し側で判定）。
 */
enum class ReviewFrequency {
    EVERY,
    EVERY_30_MIN,
    NEVER;

    fun shouldAsk(lastAskedAt: Long?, now: Long): Boolean = when (this) {
        NEVER -> false
        EVERY -> true
        // 時計が戻った（lastAskedAt が未来）時は出す
        EVERY_30_MIN -> lastAskedAt == null || now < lastAskedAt || now - lastAskedAt >= INTERVAL_MILLIS
    }

    companion object {
        const val INTERVAL_MILLIS = 30L * 60 * 1000
        fun parse(name: String?): ReviewFrequency? = entries.firstOrNull { it.name == name }
    }
}
