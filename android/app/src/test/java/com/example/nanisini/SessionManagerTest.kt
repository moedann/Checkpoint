package com.example.nanisini

import org.junit.Assert.*
import org.junit.Test

class SessionManagerTest {
    private fun draft(pkg: String = "youtube", duration: Long = 60_000) = SessionDraft(
        packageName = pkg, applicationLabel = pkg, purposeText = "二次関数の解説を見る",
        durationMillis = duration, currentActivityCategoryId = "study",
        currentActivityCategoryName = "勉強", currentActivityDetail = "数学の宿題",
    )

    @Test fun purposeSessionCreationRetainsReturnPoint() {
        val manager = SessionManager(TestClock(0))
        manager.onForegroundAppChanged("youtube", "YouTube")
        val session = manager.startSession(draft())
        assertEquals("youtube", session.packageName)
        assertEquals("数学の宿題", manager.currentReturnPoint()?.detail)
        assertEquals(PurposeSessionState.ACTIVE, session.purposeSessionState)
    }

    @Test fun switchingTargetAppsKeepsOldTimerAndRequiresNormalStartForNewApp() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val original = manager.startSession(draft(duration = 600_000))
        clock.advance(300_000)
        val decision = manager.onForegroundAppChanged("chrome", "Chrome")
        assertTrue(decision.shouldShowStartOverlay)
        assertEquals(300_000, manager.elapsedMillis(original))
        assertNull(decision.replacedSession)
        assertEquals(TimerState.RUNNING, manager.sessionFor("youtube")?.timerState)
        assertEquals("draft:chrome", decision.activeSession?.sessionId)
        manager.startSession(draft("chrome", 600_000))
        assertEquals(2, manager.snapshot().size)
        assertEquals("数学の宿題", manager.currentReturnPoint()?.detail)
    }

    @Test fun homeRoundTripResumesSameAppWithoutCreatingNewSession() {
        val manager = SessionManager(TestClock(0))
        manager.onForegroundAppChanged("youtube", "YouTube"); manager.startSession(draft())
        manager.pauseForegroundSession()
        val returned = manager.onForegroundAppChanged("youtube", "YouTube")
        assertFalse(returned.shouldShowStartOverlay)
    }

    // D-005：時間は対象アプリが前面にある間だけ進む
    @Test fun countdownStopsWhileTargetAppIsClosed() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val session = manager.startSession(draft(duration = 600_000))
        clock.advance(300_000); manager.pauseForegroundSession()
        clock.advance(3_600_000)
        assertTrue(manager.expireDueSessions().isEmpty())
        assertNull(manager.nearestRunningDeadline())
        manager.onForegroundAppChanged("youtube", "YouTube")
        assertEquals(clock.now() + 300_000, manager.nearestRunningDeadline())
        clock.advance(299_999)
        assertTrue(manager.expireDueSessions().isEmpty())
        clock.advance(1)
        assertEquals(session.sessionId, manager.expireDueSessions().single().sessionId)
        assertTrue(manager.expireDueSessions().isEmpty())
    }

    @Test fun remainingIsFrozenOffForeground() {
        val clock = TestClock(1_000); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube")
        manager.startSession(draft(duration = 60_000))
        clock.advance(12_000)
        val paused = manager.pauseForegroundSession()!!
        assertFalse(paused.isForeground)
        assertEquals(SessionManager.PAUSED_DEADLINE, paused.timerDeadlineElapsedRealtime)
        assertEquals(48_000, manager.remainingMillis(paused))
        clock.advance(30_000)
        assertEquals(48_000, manager.remainingMillis(paused))
        assertEquals(48_000, TimerNotificationController.remainingForNotification(manager.sessionFor("youtube")!!, clock.now()))
        val resumed = manager.onForegroundAppChanged("youtube", "YouTube").activeSession!!
        assertTrue(resumed.isForeground)
        assertEquals(clock.now() + 48_000, resumed.timerDeadlineElapsedRealtime)
    }

    // D-007：確認画面の表示中は時間を進めない
    @Test fun confirmationScreenPausesTimer() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); manager.startSession(draft(duration = 60_000))
        clock.advance(10_000)
        manager.suspendForegroundUsage()
        clock.advance(120_000)
        assertTrue(manager.expireDueSessions().isEmpty())
        manager.resumeForegroundUsage()
        assertEquals(50_000, manager.remainingMillis(manager.sessionFor("youtube")!!))
    }

    @Test fun extensionAddsToRemainingForegroundTime() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); manager.startSession(draft(duration = 60_000))
        clock.advance(60_000)
        val expired = manager.expireDueSessions().single()
        clock.advance(5_000) // 時間切れ画面を見ている間
        val extended = manager.extendSession(SessionDraft(packageName = "youtube", purposeText = expired.purposeText, durationMillis = 180_000))!!
        assertEquals(clock.now() + 180_000, extended.timerDeadlineElapsedRealtime)
        assertEquals(180_000, manager.remainingMillis(extended))
    }

    @Test fun extensionKeepsPurposeAndReturnPointForSameApp() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val original = manager.startSession(draft(duration = 100))
        clock.advance(100); manager.expireDueSessions()
        manager.setExtensionInput("youtube")
        val extended = manager.extendSession(draft("youtube", 180_000))!!
        assertEquals(original.sessionId, extended.sessionId)
        assertEquals(original.purposeText, extended.purposeText)
        assertEquals("数学の宿題", manager.currentReturnPoint()?.detail)
    }

    @Test fun extensionCanRecordAConsciousPurposeChangeInTheSameSession() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube")
        val original = manager.startSession(draft(duration = 100))
        clock.advance(100); manager.expireDueSessions(); manager.setExtensionInput("youtube")
        val changed = manager.extendSession(
            draft("youtube", 300_000).copy(
                purposeCategoryId = "work",
                purposeItemId = "purpose-work-5",
                purposeText = "Flutterの解説動画を見る",
            ),
        )!!
        assertEquals(original.sessionId, changed.sessionId)
        assertEquals("Flutterの解説動画を見る", changed.purposeText)
        assertEquals("purpose-work-5", changed.purposeItemId)
        assertEquals(1, changed.extensionCount)
    }

    @Test fun abandonStopsOldSessionAndOldExpiryCallbackIsIgnored() {
        val manager = SessionManager(TestClock(0))
        manager.onForegroundAppChanged("youtube", "YouTube"); val old = manager.startSession(draft())
        val closed = manager.abandonSession()!!
        assertEquals(PurposeSessionState.ABANDONED, closed.purposeSessionState)
        assertEquals(TimerState.CLOSED, closed.timerState)
        assertNull(manager.expireSessionById(old.sessionId))
    }

    @Test fun resetClearsTransientPurposeSessionAndReturnPoint() {
        val manager = SessionManager(TestClock(0))
        manager.onForegroundAppChanged("youtube", "YouTube"); manager.startSession(draft())
        manager.reset()
        assertNull(manager.activeSession()); assertNull(manager.currentReturnPoint())
    }

    // C-4：切替の確認
    @Test fun runningSessionInAnotherAppIsContinuationCandidate() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val original = manager.startSession(draft(duration = 600_000))
        clock.advance(100_000)
        manager.onForegroundAppChanged("chrome", "Chrome")
        assertEquals(original.sessionId, manager.continuationCandidate("chrome")?.sessionId)
        assertNull("同じアプリへ戻る時は確認しない", manager.continuationCandidate("youtube"))
    }

    @Test fun expiredSessionIsNotContinuationCandidate() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); manager.startSession(draft(duration = 60_000))
        clock.advance(60_000); manager.expireDueSessions()
        manager.onForegroundAppChanged("chrome", "Chrome")
        assertNull(manager.continuationCandidate("chrome"))
    }

    @Test fun lastUsedSessionIsPreferredCandidate() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val youtube = manager.startSession(draft("youtube", 600_000))
        clock.advance(1_000)
        manager.onForegroundAppChanged("x", "X"); manager.startSession(draft("x", 600_000))
        clock.advance(1_000)
        manager.onForegroundAppChanged("youtube", "YouTube")
        clock.advance(1_000)
        manager.onForegroundAppChanged("chrome", "Chrome")
        assertEquals(youtube.sessionId, manager.continuationCandidate("chrome")?.sessionId)
    }

    @Test fun continuingMovesSessionAndKeepsTimeAndPurpose() {
        val clock = TestClock(0); val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube"); val original = manager.startSession(draft(duration = 600_000))
        clock.advance(240_000)
        manager.onForegroundAppChanged("chrome", "Chrome")
        clock.advance(30_000) // 確認画面の間（前面のアプリは下書き）
        val moved = requireNotNull(manager.continueIn(original.sessionId, "chrome", "Chrome"))
        assertEquals(original.sessionId, moved.sessionId)
        assertEquals("chrome", moved.packageName)
        assertEquals("二次関数の解説を見る", moved.purposeText)
        assertNull(manager.sessionFor("youtube"))
        assertEquals(1, manager.snapshot().size)
        assertEquals(360_000, manager.remainingMillis(moved))
        clock.advance(60_000)
        assertEquals("Chrome で使った時間を合計する", 300_000, manager.remainingMillis(moved))
        assertEquals("数学の宿題", manager.currentReturnPoint()?.detail)
    }

    @Test fun continuingIsRejectedForSameAppOrNonRunningSession() {
        val manager = SessionManager(TestClock(0))
        manager.onForegroundAppChanged("youtube", "YouTube"); val original = manager.startSession(draft())
        assertNull(manager.continueIn(original.sessionId, "youtube", "YouTube"))
        assertNull(manager.continueIn("missing", "chrome", "Chrome"))
    }
}
