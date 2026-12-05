package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AppUsageTallyTest {
    private var stored: String? = null
    private fun tally() = AppUsageTally({ stored }, { stored = it })
    private val min = 60_000L

    @Test
    fun countsOpensAndForegroundTimeAndIgnoresRepeatedEvents() {
        val t = tally()
        t.enter("a", 0, 100)
        t.enter("a", 5 * min, 100) // 同じアプリの続き
        t.enter("b", 10 * min, 100)
        t.stop(12 * min)
        val data = AppUsageTally.decode(stored)
        assertEquals(AppUsageTally.Count(1, 10 * min), data[100L to "a"])
        assertEquals(AppUsageTally.Count(1, 2 * min), data[100L to "b"])
    }

    @Test
    fun suggestsOftenOpenedOrLongUsedAppsWithinSevenDays() {
        val t = tally()
        var now = 0L
        repeat(6) { t.enter("often", now, 100); now += min; t.stop(now) }
        t.enter("long", now, 101); now += 70 * min; t.stop(now)
        t.enter("rare", now, 101); now += 3 * min; t.stop(now)
        repeat(9) { t.enter("old", now, 90); now += min; t.stop(now) }
        t.enter("target", now, 101); now += 90 * min; t.stop(now)
        val s = t.suggest(todayEpochDay = 101, exclude = { it == "target" })
        assertEquals(listOf("long", "often"), s.map { it.packageName })
        assertEquals(AppUsageTally.Suggestion("often", 6, 6), s[1])
    }

    @Test
    fun keepsOnlyFourteenDaysAndClears() {
        val t = tally()
        t.enter("a", 0, 100); t.stop(min)
        t.enter("b", 2 * min, 114)
        assertTrue(AppUsageTally.decode(stored).keys.none { it.first == 100L })
        t.clear()
        assertTrue(AppUsageTally.decode(stored).isEmpty())
    }
}
