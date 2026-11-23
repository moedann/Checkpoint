package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class StartAppPickerTest {
    private val known = SupportedTargetApps.packageNames
    private fun c(pkg: String, min: Int?, cat: Int = -1) = StartAppPicker.Candidate(pkg, min, cat)

    @Test
    fun ranksByUsageSkipsUtilitiesAndSelectsAnHourOrMore() {
        val picks = StartAppPicker.pick(
            listOf(
                c("com.google.android.youtube", 320), c("jp.naver.line.android", 500), c("me", 900),
                c("game.puzzle", 85, 0), c("com.instagram.android", 32), c("rare.app", 10),
                c("maps.other", 200, 6),
            ),
            selfPackage = "me", knownTimeSinks = known,
        )
        assertEquals(listOf("com.google.android.youtube", "game.puzzle", "com.instagram.android"), picks.map { it.packageName })
        assertEquals(listOf(true, true, false), picks.map { it.selected })
    }

    @Test
    fun withoutUsageFallsBackToKnownListThenCategoriesAllSelected() {
        val picks = StartAppPicker.pick(
            listOf(c("game.puzzle", null, 0), c("com.google.android.youtube", null), c("notes.app", null, 7), c("jp.naver.line.android", null, 4)),
            selfPackage = "me", knownTimeSinks = known,
        )
        assertEquals(listOf("com.google.android.youtube", "game.puzzle"), picks.map { it.packageName })
        assertEquals(listOf(true, true), picks.map { it.selected })
    }

    @Test
    fun showsAtMostSix() {
        val picks = StartAppPicker.pick((1..9).map { c("app$it", 100 + it) }, "me", known)
        assertEquals(6, picks.size)
        assertEquals("app9", picks.first().packageName)
    }
}
