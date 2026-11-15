package com.example.nanisini

/**
 * 開く前の画面で「終わったらどこに戻る？」に出す候補。
 * めざす検定がある時は「（検定名）の勉強」を候補の先頭に足す。既定（選択済み）にはしない：
 * 戻る場所は検定と同じとは限らないため（2026-11-15 ユーザー指示）。
 */
object ReturnPointPresets {
    private val base = listOf("アプリ開発", "勉強", "読書")

    fun of(examName: String): List<String> {
        val exam = examName.trim()
        if (exam.isEmpty()) return base
        return (listOf("${exam}の勉強") + base).distinct()
    }
}
