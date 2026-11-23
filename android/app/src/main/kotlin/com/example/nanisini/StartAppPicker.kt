package com.example.nanisini

/**
 * はじめの画面の「守るアプリ」（D-058）。端末のアプリから、守る候補と最初から選んでおくものを決める。
 * 多めに選んでも損はない（開かないアプリには何も出ない）ので、迷う時は選んだ状態にする。
 */
object StartAppPicker {
    data class Candidate(
        val packageName: String,
        /** 直近7日の前面時間（分）。使用状況を読めない時は null。 */
        val minutes: Int?,
        /** アプリ自身が付けた分類（ApplicationInfo.category）。 */
        val category: Int,
    )

    data class Pick(val packageName: String, val minutes: Int?, val selected: Boolean)

    // ApplicationInfo.CATEGORY_* の値（JVM のテストで android.jar を使わずに済むよう値で持つ）
    private const val CATEGORY_GAME = 0
    private const val CATEGORY_VIDEO = 2
    private const val CATEGORY_SOCIAL = 4
    private const val CATEGORY_NEWS = 5
    private const val CATEGORY_MAPS = 6
    private const val CATEGORY_PRODUCTIVITY = 7
    private val timeSinkCategories = setOf(CATEGORY_GAME, CATEGORY_VIDEO, CATEGORY_SOCIAL, CATEGORY_NEWS)

    /** 連絡・用事のアプリ。守る候補に出さない（分類が SNS でも LINE は連絡に使う）。 */
    val utilityPackages = setOf(
        "jp.naver.line.android", "com.whatsapp", "com.facebook.orca", "org.telegram.messenger",
        "com.google.android.gm", "com.google.android.apps.messaging", "com.google.android.dialer",
        "com.google.android.apps.maps", "jp.ne.paypay.android.app", "com.google.android.apps.walletnfcrel",
        "jp.co.yahoo.android.apps.transit", "com.google.android.GoogleCamera", "com.android.settings",
        "com.google.android.calendar", "com.google.android.contacts", "com.google.android.deskclock",
        "com.google.android.calculator", "com.google.android.apps.photos", "com.android.vending",
        "com.google.android.inputmethod.latin",
    )

    const val SHOW_MAX = 6
    const val SHOW_MIN_MINUTES = 15
    const val SELECT_MIN_MINUTES = 60

    fun pick(candidates: List<Candidate>, selfPackage: String, knownTimeSinks: Set<String>): List<Pick> {
        val usable = candidates.filter {
            it.packageName != selfPackage && it.packageName !in utilityPackages &&
                it.category != CATEGORY_MAPS && it.category != CATEGORY_PRODUCTIVITY
        }
        val hasUsage = usable.any { (it.minutes ?: 0) > 0 }
        if (hasUsage) {
            return usable.filter { (it.minutes ?: 0) >= SHOW_MIN_MINUTES }
                .sortedWith(compareByDescending<Candidate> { it.minutes ?: 0 }.thenBy { it.packageName })
                .take(SHOW_MAX)
                .map { Pick(it.packageName, it.minutes, (it.minutes ?: 0) >= SELECT_MIN_MINUTES) }
        }
        // 使用時間がない時：時間を取られやすいアプリの一覧 → 分類で拾ったもの、を選んだ状態で
        val known = usable.filter { it.packageName in knownTimeSinks }.sortedBy { it.packageName }
        val byCategory = usable.filter { it.packageName !in knownTimeSinks && it.category in timeSinkCategories }.sortedBy { it.packageName }
        return (known + byCategory).take(SHOW_MAX).map { Pick(it.packageName, null, true) }
    }
}
