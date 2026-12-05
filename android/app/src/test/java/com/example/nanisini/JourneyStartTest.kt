package com.example.nanisini

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Test

class JourneyStartTest {
    private val today = LocalDate.of(2026, 11, 20)

    @Test
    fun firstGoalStartsToday() {
        assertEquals("2026-11-20", journeyStartedOn(JourneyGoalModel("", ""), "情報処理検定1級", "2027-03-06", today))
    }

    @Test
    fun sameGoalKeepsTheStart() {
        val old = JourneyGoalModel("情報処理検定1級", "2027-03-06", "2026-11-01")
        assertEquals("2026-11-01", journeyStartedOn(old, "情報処理検定1級", "2027-03-06", today))
    }

    @Test
    fun changingTheExamOrDateRestarts() {
        val old = JourneyGoalModel("情報処理検定1級", "2027-03-06", "2026-11-01")
        assertEquals("2026-11-20", journeyStartedOn(old, "基本情報技術者", "2027-03-06", today))
        assertEquals("2026-11-20", journeyStartedOn(old, "情報処理検定1級", "2027-04-10", today))
    }

    @Test
    fun goalSavedBeforeThisFeatureGetsAStart() {
        assertEquals("2026-11-20", journeyStartedOn(JourneyGoalModel("情報処理検定1級", "2027-03-06"), "情報処理検定1級", "2027-03-06", today))
    }
}
