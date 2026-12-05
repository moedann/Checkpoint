package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ReviewFrequencyTest {
    private val min = 60_000L

    @Test
    fun everyAndNever() {
        assertTrue(ReviewFrequency.EVERY.shouldAsk(1000L, 1001L))
        assertFalse(ReviewFrequency.NEVER.shouldAsk(null, 0L))
    }

    @Test
    fun thirtyMinutesGate() {
        val f = ReviewFrequency.EVERY_30_MIN
        assertTrue(f.shouldAsk(null, 0L))
        assertFalse(f.shouldAsk(0L, 29 * min))
        assertTrue(f.shouldAsk(0L, 30 * min))
        // 時計が戻った時は出す
        assertTrue(f.shouldAsk(100 * min, 10 * min))
    }

    @Test
    fun parseUnknownIsNull() {
        assertEquals(ReviewFrequency.EVERY, ReviewFrequency.parse("EVERY"))
        assertEquals(null, ReviewFrequency.parse("bogus"))
    }
}
