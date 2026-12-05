package com.example.nanisini

/** 新形式の問題集の出題単位。本文を共有する問題は1つの単位にまとめる。 */
data class PackUnitRef(val packId: String, val questionIds: List<String>)

/** ゲートで1回に出すもの。文字問題（既存）か、新形式の出題単位。 */
sealed class GateItem {
    data class Legacy(val question: ReviewQuestionModel) : GateItem()
    data class Pack(val unit: PackUnitRef) : GateItem()
    /** その場で作った問題（頭の回転の計算、D-059）。payload は問題集の1単位と同じ形の JSON。 */
    data class Generated(val payload: String) : GateItem()
}

object PackUnits {
    /**
     * 問題（id, passageId）の並びから出題単位を作る。passageId が同じ問題は、
     * 最初に出てきた位置に1つの単位としてまとめる。
     */
    fun group(packId: String, questions: List<Pair<String, String?>>): List<PackUnitRef> {
        val units = mutableListOf<MutableList<String>>()
        val byPassage = hashMapOf<String, MutableList<String>>()
        for ((id, passageId) in questions) {
            if (passageId == null) {
                units += mutableListOf(id)
            } else {
                val existing = byPassage[passageId]
                if (existing != null) existing += id else mutableListOf(id).also { byPassage[passageId] = it; units += it }
            }
        }
        return units.map { PackUnitRef(packId, it.toList()) }
    }
}

class GateQuestionSelector(
    private val shuffle: (List<GateItem>) -> List<GateItem> = { it.shuffled() },
) {
    /** 有効な文字問題と新形式の出題単位から、count 個の単位を無作為に選ぶ。 */
    fun select(legacy: List<ReviewQuestionModel>, packUnits: List<PackUnitRef>, count: Int): List<GateItem> {
        if (count <= 0) return emptyList()
        val pool = legacy.filter { it.isEnabled }.map { GateItem.Legacy(it) } + packUnits.map { GateItem.Pack(it) }
        return shuffle(pool).take(count)
    }
}
