package com.example.nanisini

/**
 * 利用中のセッションと戻る場所を端末内に保存し、サービスの作り直し後に戻す（D-008・D-038）。
 *
 * - 同じ起動の間（サービスの作り直し・ロック）：利用中のセッションを戻す。前面かどうかは分からないので止めた状態で戻す。
 * - 再起動をまたいだ時：経過時間の基準が変わるため、セッションは戻さない（終了扱い）。戻る場所だけ戻す。
 * - 入力途中の下書き（目的を決める前）は戻さない。
 * Android に依存しない（単体テストのため）。文字列は行とタブで区切り、値の中のタブ・改行はエスケープする。
 */
object SessionPersistence {
    private const val VERSION = "v1"
    /** 起動時刻の比較で許すずれ。時計合わせ程度のずれは同じ起動とみなす。 */
    const val SAME_BOOT_TOLERANCE_MILLIS = 120_000L

    data class State(val bootWallClock: Long, val sessions: List<ActiveSession>, val returnPoint: ReturnPoint?)

    fun isSameBoot(savedBootWallClock: Long, currentBootWallClock: Long): Boolean =
        kotlin.math.abs(savedBootWallClock - currentBootWallClock) <= SAME_BOOT_TOLERANCE_MILLIS

    fun encode(state: State): String = buildString {
        append(VERSION).append('\t').append(state.bootWallClock).append('\n')
        state.returnPoint?.let { append(row("R", it.categoryId, it.category, it.detail)).append('\n') }
        state.sessions.forEach { s ->
            append(
                row(
                    "S", s.sessionId, s.packageName, s.applicationLabel, s.purposeCategoryId, s.purposeItemId, s.purposeText,
                    s.timerStartedElapsedRealtime.toString(), s.timerDurationMillis.toString(), s.timerDeadlineElapsedRealtime.toString(),
                    s.actualForegroundUsageMillis.toString(), s.segmentActualUsageMillis.toString(),
                    s.currentActivityCategoryId, s.currentActivityCategoryName, s.currentActivityDetail,
                    s.timerState.name, s.extensionCount.toString(), s.purposeSessionState.name, s.nextActionDetail,
                ),
            ).append('\n')
        }
    }

    fun decode(raw: String?): State? = runCatching {
        val lines = raw.orEmpty().split('\n').filter { it.isNotEmpty() }
        val head = lines.firstOrNull()?.split('\t') ?: return null
        if (head.size != 2 || head[0] != VERSION) return null
        var returnPoint: ReturnPoint? = null
        val sessions = mutableListOf<ActiveSession>()
        for (line in lines.drop(1)) {
            val f = line.split('\t').map(::unescape)
            when (f.firstOrNull()) {
                "R" -> if (f.size == 4) returnPoint = ReturnPoint(f[1], f[2], f[3].orEmpty())
                "S" -> if (f.size == 19) sessions += ActiveSession(
                    sessionId = f[1]!!, packageName = f[2]!!, applicationLabel = f[3].orEmpty(),
                    purposeCategoryId = f[4], purposeItemId = f[5], purposeText = f[6],
                    timerStartedElapsedRealtime = f[7]!!.toLong(), timerDurationMillis = f[8]!!.toLong(),
                    timerDeadlineElapsedRealtime = f[9]!!.toLong(), actualForegroundUsageMillis = f[10]!!.toLong(),
                    segmentActualUsageMillis = f[11]!!.toLong(), currentActivityCategoryId = f[12],
                    currentActivityCategoryName = f[13], currentActivityDetail = f[14],
                    timerState = TimerState.valueOf(f[15]!!), extensionCount = f[16]!!.toInt(),
                    purposeSessionState = PurposeSessionState.valueOf(f[17]!!), nextActionDetail = f[18],
                )
            }
        }
        State(head[1].toLong(), sessions, returnPoint)
    }.getOrNull()

    /**
     * 保存した状態から戻すセッション。同じ起動の時だけ、止めた状態で戻す。
     * 時間切れの画面や延長の入力中だったものは、もう一度時間切れの画面を出すため EXPIRED_PENDING にする。
     */
    fun sessionsToRestore(state: State, currentBootWallClock: Long): List<ActiveSession> {
        if (!isSameBoot(state.bootWallClock, currentBootWallClock)) return emptyList()
        return state.sessions
            .filter { it.timerState !in setOf(TimerState.INPUT_REQUIRED, TimerState.CLOSED) }
            .map {
                it.copy(
                    isForeground = false,
                    foregroundStartedElapsedRealtime = null,
                    timerState = when (it.timerState) {
                        TimerState.EXPIRED_PRESENTED, TimerState.EXTENSION_INPUT -> TimerState.EXPIRED_PENDING
                        else -> it.timerState
                    },
                    timerDeadlineElapsedRealtime = if (it.timerState == TimerState.RUNNING) SessionManager.PAUSED_DEADLINE else it.timerDeadlineElapsedRealtime,
                )
            }
    }

    private fun row(vararg values: String?): String = values.joinToString("\t") { escape(it) }

    internal fun escape(v: String?): String =
        if (v == null) "\\0" else v.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n").replace("\r", "\\r")

    internal fun unescape(v: String): String? {
        if (v == "\\0") return null
        val out = StringBuilder()
        var i = 0
        while (i < v.length) {
            val c = v[i]
            if (c == '\\' && i + 1 < v.length) {
                when (v[i + 1]) {
                    't' -> out.append('\t'); 'n' -> out.append('\n'); 'r' -> out.append('\r'); '\\' -> out.append('\\')
                    else -> out.append(v[i + 1])
                }
                i += 2
            } else { out.append(c); i++ }
        }
        return out.toString()
    }
}
