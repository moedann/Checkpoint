package com.example.nanisini

/**
 * 回答の記録（取り組んだ／理解できたの集計用）。端末内の SharedPreferences に保存する。
 * 1行に「時刻(ms)<TAB>問題ID<TAB>正誤(1/0)」。問題文や入力した答えは含めない。
 * 保存期間は [RETENTION_MILLIS]、件数は [MAX_ENTRIES] まで。
 */
object StudyLog {
    const val MAX_ENTRIES = 3000
    const val RETENTION_MILLIS = 120L * 24 * 60 * 60 * 1000

    fun decode(raw: String?): List<StudyAnswerEntry> =
        raw.orEmpty().lineSequence().mapNotNull { line ->
            val parts = line.split('\t')
            if (parts.size != 3) return@mapNotNull null
            val at = parts[0].toLongOrNull() ?: return@mapNotNull null
            val id = parts[1].takeIf { it.isNotBlank() } ?: return@mapNotNull null
            when (parts[2]) {
                "1" -> StudyAnswerEntry(at, id, true)
                "0" -> StudyAnswerEntry(at, id, false)
                else -> null
            }
        }.toList()

    fun encode(entries: List<StudyAnswerEntry>): String =
        entries.joinToString("\n") { "${it.answeredAt}\t${clean(it.questionId)}\t${if (it.correct) 1 else 0}" }

    fun append(entries: List<StudyAnswerEntry>, entry: StudyAnswerEntry): List<StudyAnswerEntry> =
        (entries + entry)
            .filter { entry.answeredAt - it.answeredAt <= RETENTION_MILLIS }
            .takeLast(MAX_ENTRIES)

    private fun clean(id: String) = id.replace('\t', ' ').replace('\n', ' ')

    /**
     * 直近の正誤を持たない既存データ（v0.2 より前の回答）の扱い。
     * 回答した全回が正解なら理解できたとみなし、1回でも間違えていれば次に答えるまで未判定にする。
     */
    fun inferLastCorrect(stored: Boolean?, answerCount: Int, correctCount: Int): Boolean? =
        stored ?: if (answerCount > 0 && correctCount >= answerCount) true else null
}

/** 時刻だけの記録（「戻ると選んだ」）。1行に1つの時刻(ms)。期間・件数の上限は StudyLog と同じ。 */
object TimestampLog {
    fun decode(raw: String?): List<Long> = raw.orEmpty().lineSequence().mapNotNull { it.trim().toLongOrNull() }.toList()
    fun encode(values: List<Long>): String = values.joinToString("\n")
    fun append(values: List<Long>, now: Long): List<Long> =
        (values + now).filter { now - it <= StudyLog.RETENTION_MILLIS }.takeLast(StudyLog.MAX_ENTRIES)
}
