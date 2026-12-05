package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class ExpirationChoicesTest {
    @Test
    fun extensionChoicesAreThreeFiveTen() {
        assertEquals(listOf(3, 5, 10), ExpirationChoices.extensionMinutes)
    }

    @Test
    fun headlineUsesPlaceOrFallsBack() {
        assertEquals("読書に戻る", ExpirationChoices.returnHeadline(" 読書 "))
        assertEquals("元の作業に戻る", ExpirationChoices.returnHeadline(""))
        assertEquals("元の作業に戻る", ExpirationChoices.returnHeadline(null))
    }
}
