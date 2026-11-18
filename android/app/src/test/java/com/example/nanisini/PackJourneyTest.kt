package com.example.nanisini

import org.junit.Assert.*
import org.junit.Test

class PackJourneyTest {
    @Test fun idsRoundTripWithColons() {
        val id = PackJourney.questionId("a:b", "q1")
        assertTrue(PackJourney.isPackQuestionId(id))
        assertEquals("a:b" to "q1", PackJourney.parse(id))
        assertNull(PackJourney.parse("uuid-1234"))
    }

    @Test fun questionsCarryLastResultAndBookIsPackId() {
        val texts = mapOf("p1" to listOf("q1" to "問1", "q2" to "問2"))
        val qs = PackJourney.questions(texts) { mapOf("q1" to true) }
        assertEquals(listOf("p1", "p1"), qs.map { it.bookId })
        val q1 = qs.first { it.id == PackJourney.questionId("p1", "q1") }
        assertEquals(true, q1.lastCorrect)
        assertEquals(1, q1.answerCount)
        val q2 = qs.first { it.id == PackJourney.questionId("p1", "q2") }
        assertNull(q2.lastCorrect)
        assertEquals(0, q2.answerCount)
    }

    @Test fun booksUsePackIdsAndTitles() {
        val books = PackJourney.books(listOf(QuestionPackSummaryModel("p1", "簿記", "簿記3級", 10, 5L)))
        assertEquals("p1", books.single().id)
        assertEquals("簿記", books.single().title)
    }
}
