package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class ReturnPointPresetsTest {
    @Test
    fun withoutExamKeepsBaseCandidates() {
        assertEquals(listOf("アプリ開発", "勉強", "読書"), ReturnPointPresets.of(" "))
    }

    @Test
    fun examStudyIsAddedFirst() {
        assertEquals(listOf("基本情報の勉強", "アプリ開発", "勉強", "読書"), ReturnPointPresets.of(" 基本情報 "))
    }
}
