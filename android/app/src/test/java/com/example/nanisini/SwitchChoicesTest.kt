package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Test

class SwitchChoicesTest {
    @Test fun remainingIsRoundedUpToMinutes() {
        assertEquals("1分未満", SwitchChoices.remainingLabel(59_999))
        assertEquals("約1分", SwitchChoices.remainingLabel(60_000))
        assertEquals("約6分", SwitchChoices.remainingLabel(5 * 60_000 + 1))
    }

    @Test fun headlineNamesTheOpenedApp() {
        assertEquals("Chrome を開きました", SwitchChoices.headline("Chrome"))
        assertEquals("アプリ を開きました", SwitchChoices.headline(""))
    }
}
