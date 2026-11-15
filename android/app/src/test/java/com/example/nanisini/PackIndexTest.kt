package com.example.nanisini

import org.junit.Assert.*
import org.junit.Test

class PackIndexTest {
    private val packs = listOf(
        PackIndex.Pack("pack:a", "題名\tタブ", listOf(PackIndex.Question("Q1", "1行目\n2行目"), PackIndex.Question("Q2", ""))),
        PackIndex.Pack("b", "B", listOf(PackIndex.Question("x", "問"))),
    )

    @Test fun packsRoundTripWithTabsAndNewlines() {
        assertEquals(packs, PackIndex.decodePacks(PackIndex.encodePacks(packs)))
        assertEquals(emptyList<PackIndex.Pack>(), PackIndex.decodePacks("bad"))
        assertEquals(emptyList<PackIndex.Pack>(), PackIndex.decodePacks(null))
    }

    @Test fun idsSurviveColonsInPackIds() {
        val id = PackIndex.questionId("pack:a", "Q1")
        assertTrue(PackIndex.isPackId(id))
        assertEquals("pack:a" to "Q1", PackIndex.parseQuestionId(id))
        assertNull(PackIndex.parseQuestionId(PackIndex.bookId("pack:a")))
        assertFalse(PackIndex.isPackId("1234-uuid"))
    }

    @Test fun resultsRoundTripAndPrune() {
        val a1 = PackIndex.questionId("pack:a", "Q1")
        val gone = PackIndex.questionId("old", "Z")
        val results = mapOf(a1 to true, PackIndex.questionId("b", "x") to false, gone to true)
        assertEquals(results, PackIndex.decodeResults(PackIndex.encodeResults(results)))
        assertFalse(gone in PackIndex.pruneResults(results, packs))
        assertEquals(2, PackIndex.pruneResults(results, packs).size)
    }

    @Test fun questionsBecomeBooksAndReviewQuestions() {
        val a1 = PackIndex.questionId("pack:a", "Q1")
        val qs = PackIndex.questions(packs, mapOf(a1 to true))
        assertEquals(3, qs.size)
        assertEquals(true, qs.first { it.id == a1 }.lastCorrect)
        assertNull(qs.first { it.id == PackIndex.questionId("pack:a", "Q2") }.lastCorrect)
        assertEquals(PackIndex.bookId("pack:a"), qs.first().bookId)
        assertEquals(listOf("題名\tタブ", "B"), PackIndex.books(packs).map { it.title })
    }
}
