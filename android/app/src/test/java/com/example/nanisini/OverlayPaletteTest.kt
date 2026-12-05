package com.example.nanisini

import org.junit.Assert.assertTrue
import org.junit.Test

class OverlayPaletteTest {
    @Test
    fun textMeetsContrastInBothThemes() {
        for (p in listOf(OverlayPalette.light, OverlayPalette.dark)) {
            for ((fg, bg) in listOf(p.ink to p.paper, p.ink to p.card, p.ink to p.sand, p.muted to p.paper, p.muted to p.card, p.onVerm to p.verm)) {
                val ratio = OverlayPalette.contrast(fg, bg)
                assertTrue("contrast $ratio < 4.5", ratio >= 4.5)
            }
            // 枠線など文字以外は 3.0
            assertTrue(OverlayPalette.contrast(p.line, p.paper) >= 3.0)
        }
    }
}
