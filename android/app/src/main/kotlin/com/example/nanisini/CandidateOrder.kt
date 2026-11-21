package com.example.nanisini

/**
 * 目的・戻る場所の候補の並び（設定の候補の編集画面で並べ替える、D-056）。
 * 保存した順に並べ、順番の無い候補（新しく足したもの・初期の候補）は元の順のまま後ろに付ける。
 */
object CandidateOrder {
    fun <T> apply(items: List<T>, order: List<String>, id: (T) -> String): List<T> {
        if (order.isEmpty()) return items
        val index = order.withIndex().associate { it.value to it.index }
        val (known, rest) = items.partition { id(it) in index }
        return known.sortedBy { index.getValue(id(it)) } + rest
    }
}
