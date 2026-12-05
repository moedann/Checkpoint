package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class BrainQuestionsTest {
    @Test
    fun everyProblemHasFourDistinctPositiveChoicesIncludingTheAnswer() {
        val random = Random(7)
        repeat(500) {
            val p = BrainQuestions.problem(random)
            assertEquals(4, p.choices.size)
            assertEquals(4, p.choices.toSet().size)
            assertTrue(p.answer in p.choices)
            assertTrue(p.choices.all { it > 0 })
            val (a, op, b) = p.text.removeSuffix(" = ?").split(" ")
            val expected = when (op) { "×" -> a.toInt() * b.toInt(); "＋" -> a.toInt() + b.toInt(); else -> a.toInt() - b.toInt() }
            assertEquals(expected, p.answer)
        }
    }
}
