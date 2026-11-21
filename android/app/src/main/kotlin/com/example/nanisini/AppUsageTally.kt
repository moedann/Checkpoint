package com.example.nanisini

/**
 * よく開いているアプリの提案（D-057）のために、前面に来た回数と前面の時間を日付・パッケージごとに数える。
 * 画面の中身やアプリ内の操作は扱わない。端末内に [KEEP_DAYS] 日分だけ残す。
 */
class AppUsageTally(
    private val load: () -> String?,
    private val save: (String) -> Unit,
) {
    data class Count(val opens: Int, val foregroundMillis: Long)
    data class Suggestion(val packageName: String, val opens: Int, val minutes: Int)

    private var current: String? = null
    private var currentSince = 0L
    private var currentDay = 0L

    /** 除外されないアプリが前面に来た。同じアプリが続く時は何もしない。 */
    fun enter(packageName: String, nowMillis: Long, epochDay: Long) {
        if (packageName == current) return
        val data = decode(load())
        closeInto(data, nowMillis)
        val key = epochDay to packageName
        val c = data[key] ?: Count(0, 0)
        data[key] = c.copy(opens = c.opens + 1)
        current = packageName; currentSince = nowMillis; currentDay = epochDay
        save(encode(prune(data, epochDay)))
    }

    /** ホーム・除外アプリ・画面オフ・停止中など、数えない状態になった。 */
    fun stop(nowMillis: Long) {
        if (current == null) return
        val data = decode(load())
        closeInto(data, nowMillis)
        current = null
        save(encode(data))
    }

    fun clear() { current = null; save("") }

    fun suggest(todayEpochDay: Long, exclude: (String) -> Boolean, days: Int = 7, limit: Int = 4): List<Suggestion> {
        val from = todayEpochDay - days + 1
        return decode(load()).entries
            .filter { it.key.first in from..todayEpochDay && !exclude(it.key.second) }
            .groupBy({ it.key.second }, { it.value })
            .map { (pkg, counts) -> Suggestion(pkg, counts.sumOf { it.opens }, (counts.sumOf { it.foregroundMillis } / 60_000L).toInt()) }
            .filter { it.opens >= 5 || it.minutes >= 60 }
            .sortedWith(compareByDescending<Suggestion> { it.opens + it.minutes / 5.0 }.thenBy { it.packageName })
            .take(limit)
    }

    private fun closeInto(data: MutableMap<Pair<Long, String>, Count>, nowMillis: Long) {
        val pkg = current ?: return
        val add = (nowMillis - currentSince).coerceIn(0L, MAX_SPAN)
        val key = currentDay to pkg
        val c = data[key] ?: Count(0, 0)
        data[key] = c.copy(foregroundMillis = c.foregroundMillis + add)
    }

    private fun prune(data: MutableMap<Pair<Long, String>, Count>, today: Long) =
        data.filterKeys { it.first > today - KEEP_DAYS }

    companion object {
        const val KEEP_DAYS = 14
        /** サービスの止まり損ねで時間が膨らまないよう、1回分は6時間までにする。 */
        private const val MAX_SPAN = 6 * 60 * 60_000L

        fun decode(raw: String?): MutableMap<Pair<Long, String>, Count> {
            val out = linkedMapOf<Pair<Long, String>, Count>()
            raw.orEmpty().lineSequence().forEach { line ->
                val p = line.split('|')
                if (p.size != 4) return@forEach
                val day = p[0].toLongOrNull() ?: return@forEach
                out[day to p[1]] = Count(p[2].toIntOrNull() ?: 0, p[3].toLongOrNull() ?: 0L)
            }
            return out
        }

        fun encode(data: Map<Pair<Long, String>, Count>): String =
            data.entries.joinToString("\n") { "${it.key.first}|${it.key.second}|${it.value.opens}|${it.value.foregroundMillis}" }
    }
}
