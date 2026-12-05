package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class StudyLogTest {
    @Test
    fun encodeAndDecodeRoundTrip() {
        val entries = listOf(StudyAnswerEntry(1000L, "q1", true), StudyAnswerEntry(2000L, "q2", false))
        assertEquals(entries, StudyLog.decode(StudyLog.encode(entries)))
    }

    @Test
    fun brokenJsonDecodesToEmpty() {
        assertEquals(emptyList<StudyAnswerEntry>(), StudyLog.decode("x\ty"))
        assertEquals(emptyList<StudyAnswerEntry>(), StudyLog.decode(null))
    }

    @Test
    fun appendDropsOldAndExcessEntries() {
        val old = StudyAnswerEntry(0L, "old", true)
        val now = StudyLog.RETENTION_MILLIS + 10
        val result = StudyLog.append(listOf(old), StudyAnswerEntry(now, "new", false))
        assertEquals(listOf("new"), result.map { it.questionId })

        val many = (1..StudyLog.MAX_ENTRIES).map { StudyAnswerEntry(now, "q$it", true) }
        val capped = StudyLog.append(many, StudyAnswerEntry(now, "last", true))
        assertEquals(StudyLog.MAX_ENTRIES, capped.size)
        assertEquals("last", capped.last().questionId)
    }

    @Test
    fun existingAnswersAreUnderstoodOnlyWhenAllWereCorrect() {
        assertEquals(true, StudyLog.inferLastCorrect(null, 3, 3))
        assertEquals(null, StudyLog.inferLastCorrect(null, 3, 2))
        assertEquals(null, StudyLog.inferLastCorrect(null, 0, 0))
        assertEquals(false, StudyLog.inferLastCorrect(false, 3, 3))
    }

    @Test
    fun returnLogRoundTripAndRetention() {
        val now = StudyLog.RETENTION_MILLIS + 100
        val values = TimestampLog.append(listOf(1L, 200L), now)
        assertEquals(listOf(200L, now), values)
        assertEquals(values, TimestampLog.decode(TimestampLog.encode(values)))
        assertEquals(emptyList<Long>(), TimestampLog.decode("x\n"))
    }
}
