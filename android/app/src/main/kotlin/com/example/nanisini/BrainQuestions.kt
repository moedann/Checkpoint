package com.example.nanisini

import org.json.JSONArray
import org.json.JSONObject
import kotlin.random.Random

/**
 * 「頭の回転」を選んだ人に、開く前に出す計算の1問をその場で作る（D-059）。
 * 問題集の取り込みはいらない。ゲートには問題集の1単位と同じ形の JSON で渡す。
 */
object BrainQuestions {
    const val PACK_ID = "brain"

    data class Problem(val text: String, val answer: Int, val choices: List<Int>)

    /** 2桁×1桁、2桁＋2桁、3桁−2桁のどれか。答えは0より大きい。選択肢は答えを含む4つ。 */
    fun problem(random: Random = Random.Default): Problem {
        val (text, answer) = when (random.nextInt(3)) {
            0 -> { val a = random.nextInt(12, 100); val b = random.nextInt(3, 10); "$a × $b" to a * b }
            1 -> { val a = random.nextInt(18, 100); val b = random.nextInt(18, 100); "$a ＋ $b" to a + b }
            else -> { val a = random.nextInt(120, 1000); val b = random.nextInt(18, 100); "$a − $b" to a - b }
        }
        // 間違えやすい答え：一の位や十の位がずれたもの
        val near = listOf(1, 2, 10, 9, 11, 20).flatMap { listOf(answer + it, answer - it) }.filter { it > 0 }.distinct().shuffled(random)
        val choices = (listOf(answer) + near.take(3)).shuffled(random)
        return Problem("$text = ?", answer, choices)
    }

    fun payload(random: Random = Random.Default): String {
        val p = problem(random)
        val options = JSONArray()
        p.choices.forEach { options.put(JSONObject().put("text", "$it").put("correct", it == p.answer)) }
        val question = JSONObject()
            .put("id", "brain-${System.nanoTime()}")
            .put("type", "single")
            .put("question", p.text)
            .put("explanation", "${p.text.removeSuffix(" = ?")} = ${p.answer}")
            .put("options", options)
        return JSONObject()
            .put("packId", PACK_ID)
            .put("packTitle", "計算")
            .put("passage", JSONObject.NULL)
            .put("choiceSets", JSONArray())
            .put("questions", JSONArray().put(question))
            .toString()
    }
}
