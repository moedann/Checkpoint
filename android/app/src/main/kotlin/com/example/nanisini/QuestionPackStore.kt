package com.example.nanisini

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

data class QuestionPackSummaryModel(
    val id: String,
    val title: String,
    val exam: String,
    val questionCount: Int,
    val createdAt: Long,
    val answerCount: Int = 0,
    val correctCount: Int = 0,
)

/**
 * 取り込んだ問題集（JSON v2）の保存。
 * 検査はFlutter側（lib/question_pack/validator.dart）で済ませてから渡される。ここでは
 * 中身を解釈し直さず、出題単位を作るのに必要な id と passageId だけを読む。
 * 本体：filesDir/question_packs/<id>.json、一覧と解答の記録：SharedPreferences。
 */
class QuestionPackStore(context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val dir = File(appContext.filesDir, DIR_NAME)

    fun list(): List<QuestionPackSummaryModel> = synchronized(LOCK) {
        readIndex().map { s ->
            val stats = stats(s.id).values
            s.copy(answerCount = stats.sumOf { it.first }, correctCount = stats.sumOf { it.second })
        }
    }

    fun ids(): Set<String> = synchronized(LOCK) { readIndex().map { it.id }.toSet() }

    /** 保存して id を返す。JSONとして読めない、問題がない場合は null。 */
    fun add(title: String, exam: String, questionCount: Int, json: String): String? = synchronized(LOCK) {
        val parsed = runCatching { JSONObject(json) }.getOrNull() ?: return null
        val questions = parsed.optJSONArray("questions") ?: return null
        if (questions.length() == 0 || title.isBlank()) return null
        val id = UUID.randomUUID().toString()
        dir.mkdirs()
        val tmp = File(dir, "$id.json.tmp")
        val target = File(dir, "$id.json")
        val written = runCatching {
            tmp.writeText(json, Charsets.UTF_8)
            if (!tmp.renameTo(target)) error("rename failed")
        }.onFailure { Log.e(TAG, "save failed", it); tmp.delete() }.isSuccess
        if (!written) return null
        val summary = QuestionPackSummaryModel(id, title.trim(), exam.trim(), questionCount, System.currentTimeMillis())
        writeIndex(readIndex() + summary)
        id
    }

    fun json(id: String): String? = synchronized(LOCK) {
        if (readIndex().none { it.id == id }) return null
        runCatching { File(dir, "$id.json").readText(Charsets.UTF_8) }.getOrNull()
    }

    fun delete(id: String): Boolean = synchronized(LOCK) {
        val index = readIndex()
        if (index.none { it.id == id }) return false
        writeIndex(index.filterNot { it.id == id })
        File(dir, "$id.json").delete()
        prefs.edit().remove(statsKey(id)).apply()
        true
    }

    fun clear() = synchronized(LOCK) {
        prefs.edit().clear().apply()
        dir.listFiles()?.forEach { it.delete() }
    }

    /** 問題id → (回数, 正解数) */
    fun stats(id: String): Map<String, Pair<Int, Int>> {
        val obj = runCatching { JSONObject(prefs.getString(statsKey(id), "{}") ?: "{}") }.getOrNull() ?: return emptyMap()
        return buildMap {
            for (key in obj.keys()) {
                val s = obj.optJSONObject(key) ?: continue
                put(key, s.optInt("a") to s.optInt("c"))
            }
        }
    }

    /** outcomes：問題id → correct / partial / incorrect。正解数は correct だけ数える。 */
    fun record(packId: String, outcomes: Map<String, String>) = synchronized(LOCK) {
        if (readIndex().none { it.id == packId } || outcomes.isEmpty()) return
        val obj = runCatching { JSONObject(prefs.getString(statsKey(packId), "{}") ?: "{}") }.getOrDefault(JSONObject())
        for ((qid, outcome) in outcomes) {
            val s = obj.optJSONObject(qid) ?: JSONObject()
            s.put("a", s.optInt("a") + 1)
            if (outcome == "correct") s.put("c", s.optInt("c") + 1)
            // 直近が正解か（旅の道の「理解できた」、D-048）
            s.put("l", outcome == "correct")
            obj.put(qid, s)
        }
        prefs.edit().putString(statsKey(packId), obj.toString()).apply()
    }

    /** 問題id → 直近が正解か。答えたことがない問題は入らない（D-048）。 */
    fun lastCorrect(id: String): Map<String, Boolean> {
        val obj = runCatching { JSONObject(prefs.getString(statsKey(id), "{}") ?: "{}") }.getOrNull() ?: return emptyMap()
        return buildMap {
            for (key in obj.keys()) {
                val s = obj.optJSONObject(key) ?: continue
                // 記録を始める前の分は回数から推定する（全問正解なら理解できた）
                put(key, if (s.has("l")) s.optBoolean("l") else s.optInt("a") > 0 && s.optInt("a") == s.optInt("c"))
            }
        }
    }

    /** 旅の道に出すため、問題集ごとに（問題id, 問題文）を読む。読めない問題集は飛ばす。 */
    fun questionTexts(): Map<String, List<Pair<String, String>>> = synchronized(LOCK) {
        readIndex().associate { summary ->
            summary.id to runCatching {
                val questions = JSONObject(File(dir, "${summary.id}.json").readText(Charsets.UTF_8)).getJSONArray("questions")
                (0 until questions.length()).map { i -> questions.getJSONObject(i).let { it.getString("id") to it.optString("question") } }
            }.getOrDefault(emptyList())
        }
    }

    /** 指定した問題集の出題単位。読めない問題集は飛ばす（ゲートを止めない）。 */
    fun units(packIds: Set<String>): List<PackUnitRef> = synchronized(LOCK) {
        readIndex().filter { it.id in packIds }.flatMap { summary ->
            runCatching {
                val questions = JSONObject(File(dir, "${summary.id}.json").readText(Charsets.UTF_8)).getJSONArray("questions")
                val refs = (0 until questions.length()).map { i ->
                    val q = questions.getJSONObject(i)
                    q.getString("id") to q.optString("passageId").takeIf { q.has("passageId") && it.isNotBlank() }
                }
                PackUnits.group(summary.id, refs)
            }.onFailure { Log.e(TAG, "units failed: ${summary.id}", it) }.getOrDefault(emptyList())
        }
    }

    /**
     * ゲートに渡す1単位分のJSON：問題集の名前、本文、選択肢リスト、問題。
     * 問題が見つからない場合は null。
     */
    fun unitPayload(unit: PackUnitRef): String? = synchronized(LOCK) {
        val summary = readIndex().firstOrNull { it.id == unit.packId } ?: return null
        runCatching {
            val pack = JSONObject(File(dir, "${unit.packId}.json").readText(Charsets.UTF_8))
            val all = pack.getJSONArray("questions")
            val byId = (0 until all.length()).map { all.getJSONObject(it) }.associateBy { it.getString("id") }
            val questions = unit.questionIds.mapNotNull { byId[it] }
            if (questions.size != unit.questionIds.size) return null
            val passageId = questions.first().optString("passageId").takeIf { questions.first().has("passageId") }
            val passages = pack.optJSONArray("passages") ?: JSONArray()
            val passage = passageId?.let { pid -> (0 until passages.length()).map { passages.getJSONObject(it) }.firstOrNull { it.optString("id") == pid }?.optString("text") }
            JSONObject()
                .put("packId", unit.packId)
                .put("packTitle", summary.title)
                .put("passage", passage ?: JSONObject.NULL)
                .put("choiceSets", pack.optJSONArray("choiceSets") ?: JSONArray())
                .put("questions", JSONArray(questions))
                .toString()
        }.onFailure { Log.e(TAG, "payload failed: ${unit.packId}", it) }.getOrNull()
    }

    private fun readIndex(): List<QuestionPackSummaryModel> = runCatching {
        val array = JSONArray(prefs.getString(KEY_INDEX, "[]") ?: "[]")
        (0 until array.length()).map { i ->
            val o = array.getJSONObject(i)
            QuestionPackSummaryModel(o.getString("id"), o.getString("title"), o.optString("exam"), o.optInt("questionCount"), o.optLong("createdAt"))
        }
    }.getOrDefault(emptyList())

    private fun writeIndex(items: List<QuestionPackSummaryModel>) {
        val array = JSONArray()
        items.forEach { array.put(JSONObject().put("id", it.id).put("title", it.title).put("exam", it.exam).put("questionCount", it.questionCount).put("createdAt", it.createdAt)) }
        prefs.edit().putString(KEY_INDEX, array.toString()).apply()
    }

    private fun statsKey(id: String) = "stats_$id"

    private companion object {
        const val TAG = "QuestionPackStore"
        const val PREFS_NAME = "question_packs"
        const val DIR_NAME = "question_packs"
        const val KEY_INDEX = "index"
        val LOCK = Any()
    }
}
