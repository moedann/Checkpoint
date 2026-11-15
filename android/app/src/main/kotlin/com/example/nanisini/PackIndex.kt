package com.example.nanisini

/**
 * 取り込んだ問題集（.cpq.json）の索引と結果（TASK-006、D-048）。
 *
 * 問題集の本体は Flutter 側のファイルにある。Kotlin は旅の道・開く前の出題に要る分だけ持つ：
 * 問題集のID・題名、問題のID・問題文（一覧用）、問題ごとの直近の理解（理解できた／まだ）。
 * 旧形式の冊子・問題と混ぜずに保存し、スナップショットでは冊子・問題の形にして渡す。
 * Android に依存しない（単体テストのため）。
 */
object PackIndex {
    private const val SEP = '\u001F'
    private const val VERSION = "p1"

    data class Question(val id: String, val prompt: String)
    data class Pack(val packId: String, val title: String, val questions: List<Question>)

    fun bookId(packId: String) = "pack$SEP$packId"
    fun questionId(packId: String, questionId: String) = "pack$SEP$packId$SEP$questionId"
    fun isPackId(id: String) = id.startsWith("pack$SEP")

    /** 問題のIDから（問題集ID, 問題ID）。問題集の冊子IDや旧形式のIDなら null。 */
    fun parseQuestionId(id: String): Pair<String, String>? {
        if (!isPackId(id)) return null
        val parts = id.split(SEP)
        return if (parts.size == 3) parts[1] to parts[2] else null
    }

    fun encodePacks(packs: List<Pack>): String = buildString {
        append(VERSION).append('\n')
        packs.forEach { p ->
            append(row("P", p.packId, p.title)).append('\n')
            p.questions.forEach { q -> append(row("Q", q.id, q.prompt)).append('\n') }
        }
    }

    fun decodePacks(raw: String?): List<Pack> = runCatching {
        val lines = raw.orEmpty().split('\n').filter { it.isNotEmpty() }
        if (lines.firstOrNull() != VERSION) return emptyList()
        val out = mutableListOf<Pack>()
        var current: Pack? = null
        val questions = mutableListOf<Question>()
        fun flush() { current?.let { out += it.copy(questions = questions.toList()) }; questions.clear() }
        for (line in lines.drop(1)) {
            val f = line.split('\t').map(SessionPersistence::unescape)
            when (f.firstOrNull()) {
                "P" -> { flush(); current = Pack(f[1]!!, f[2].orEmpty(), emptyList()) }
                "Q" -> if (current != null) questions += Question(f[1]!!, f[2].orEmpty())
            }
        }
        flush()
        out
    }.getOrDefault(emptyList())

    /** 結果：問題のID（[questionId]）→ 直近に理解できたか。 */
    fun encodeResults(results: Map<String, Boolean>): String =
        results.entries.joinToString("\n") { row(if (it.value) "1" else "0", it.key) }

    fun decodeResults(raw: String?): Map<String, Boolean> = raw.orEmpty().split('\n').filter { it.isNotEmpty() }
        .mapNotNull { line ->
            val f = line.split('\t').map(SessionPersistence::unescape)
            val id = f.getOrNull(1) ?: return@mapNotNull null
            when (f[0]) { "1" -> id to true; "0" -> id to false; else -> null }
        }.toMap()

    /** 索引を入れ替えた時、もうない問題の結果を捨てる。 */
    fun pruneResults(results: Map<String, Boolean>, packs: List<Pack>): Map<String, Boolean> {
        val ids = packs.flatMap { p -> p.questions.map { questionId(p.packId, it.id) } }.toSet()
        return results.filterKeys { it in ids }
    }

    fun books(packs: List<Pack>): List<QuestionBookModel> = packs.map { QuestionBookModel(bookId(it.packId), it.title, 0L, 0L) }

    fun questions(packs: List<Pack>, results: Map<String, Boolean>): List<ReviewQuestionModel> = packs.flatMap { p ->
        p.questions.map { q ->
            val id = questionId(p.packId, q.id)
            ReviewQuestionModel(
                id = id, bookId = bookId(p.packId), question = q.prompt, answer = "",
                createdAt = 0L, updatedAt = 0L, isEnabled = true, lastCorrect = results[id],
                // 回数は持たない。直近の結果があれば1回とする（取り組んだの判定用）
                answerCount = if (results[id] != null) 1 else 0, correctCount = if (results[id] == true) 1 else 0,
            )
        }
    }

    private fun row(vararg values: String?): String = values.joinToString("\t") { SessionPersistence.escape(it) }
}
