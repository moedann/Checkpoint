package com.example.nanisini

import android.view.accessibility.AccessibilityEvent
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ForegroundEventFilterTest {
    private val focused = 0x40
    private val active = 0x80
    private val pip = 0x400
    private val added = 0x01
    private val bounds = 0x08

    @Test fun windowStateChangesAlwaysCount() {
        assertTrue(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED, 0))
    }

    @Test fun windowsChangedCountsOnlyWhenTheActiveWindowChanges() {
        assertTrue(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, active))
        assertTrue(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, focused or bounds))
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, added or bounds))
    }

    @Test fun pictureInPictureNeverCounts() {
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, pip))
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, pip or active or added))
    }

    @Test fun otherEventsDoNotCount() {
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_VIEW_CLICKED, active))
    }

    @Test fun removedWindowNeverCounts() {
        val removed = 0x02
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, removed or active))
        assertFalse(ForegroundEventFilter.accept(AccessibilityEvent.TYPE_WINDOWS_CHANGED, removed or focused))
    }

    @Test fun activeWindowOfAnotherAppContradicts() {
        val own = "com.example.nanisini"
        assertTrue(ActiveWindowCheck.contradicts("com.google.android.youtube", "com.google.android.apps.nexuslauncher", own))
        assertFalse(ActiveWindowCheck.contradicts("com.google.android.youtube", "com.google.android.youtube", own))
        assertFalse(ActiveWindowCheck.contradicts("com.google.android.youtube", own, own))
        assertFalse(ActiveWindowCheck.contradicts("com.google.android.youtube", null, own))
    }
}
