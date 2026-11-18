package com.example.nanisini

/**
 * 取り込んだ問題集（JSON v2）を旅の道に出すための形（D-048）。
 * 問題集は1冊の冊子（ID は問題集の ID のまま。「使用する問題冊子」の選択と同じ ID）、
 * 問題は「pack␟問題集ID␟問題ID」の ID を持つ問題として扱う。
 * Android に依存しない（単体テストのため）。
 */
object PackJourney {
    private const val SEP = '\u001F'

    fun questionId(packId: String, questionId: String) = "pack$SEP$packId$SEP$questionId"
    fun isPackQuestionId(id: String) = id.startsWith("pack$SEP")

    /** 問題の ID から（問題集ID, 問題ID）。旧形式の ID なら null。 */
    fun parse(id: String): Pair<String, String>? {
        if (!isPackQuestionId(id)) return null
        val parts = id.split(SEP)
        return if (parts.size == 3) parts[1] to parts[2] else null
    }

    fun books(packs: List<QuestionPackSummaryModel>): List<QuestionBookModel> =
        packs.map { QuestionBookModel(it.id, it.title, it.createdAt, it.createdAt) }

    fun questions(texts: Map<String, List<Pair<String, String>>>, lastCorrect: (String) -> Map<String, Boolean>): List<ReviewQuestionModel> =
        texts.flatMap { (packId, items) ->
            val last = lastCorrect(packId)
            items.map { (qid, text) ->
                val result = last[qid]
                ReviewQuestionModel(
                    id = questionId(packId, qid), bookId = packId, question = text, answer = "",
                    createdAt = 0L, updatedAt = 0L, isEnabled = true,
                    answerCount = if (result != null) 1 else 0, correctCount = if (result == true) 1 else 0,
                    lastCorrect = result,
                )
            }
        }
}
