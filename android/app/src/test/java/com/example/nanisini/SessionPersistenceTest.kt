package com.example.nanisini

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SessionPersistenceTest {
    private fun running(clock: TestClock): SessionManager {
        val manager = SessionManager(clock)
        manager.onForegroundAppChanged("youtube", "YouTube")
        manager.startSession(SessionDraft(
            packageName = "youtube", applicationLabel = "YouTube", purposeText = "解説\tを見る\n（改行あり）",
            durationMillis = 600_000, currentActivityDetail = "読書", nextActionDetail = "読書",
        ))
        return manager
    }

    @Test
    fun roundTripKeepsSessionAndEscapedText() {
        val clock = TestClock(0)
        val manager = running(clock)
        clock.advance(60_000)
        val state = SessionPersistence.State(1_000L, manager.exportSessions(), manager.currentReturnPoint())
        val decoded = SessionPersistence.decode(SessionPersistence.encode(state))!!
        assertEquals(1_000L, decoded.bootWallClock)
        assertEquals("解説\tを見る\n（改行あり）", decoded.sessions.single().purposeText)
        assertEquals(60_000, decoded.sessions.single().segmentActualUsageMillis)
        assertEquals("読書", decoded.returnPoint?.detail)
        assertNull(decoded.sessions.single().purposeItemId)
    }

    @Test
    fun sameBootRestoresPausedAndResumesWithRemainingTime() {
        val clock = TestClock(0)
        val before = running(clock)
        clock.advance(60_000)
        val state = SessionPersistence.decode(SessionPersistence.encode(
            SessionPersistence.State(1_000L, before.exportSessions(), before.currentReturnPoint()),
        ))!!
        val restored = SessionPersistence.sessionsToRestore(state, 1_500L)
        assertFalse(restored.single().isForeground)
        assertEquals(SessionManager.PAUSED_DEADLINE, restored.single().timerDeadlineElapsedRealtime)

        val after = SessionManager(clock)
        after.restore(restored, state.returnPoint)
        clock.advance(600_000) // サービスが無い間・前面に無い間は進まない
        assertTrue(after.expireDueSessions().isEmpty())
        val resumed = after.onForegroundAppChanged("youtube", "YouTube")
        assertFalse(resumed.shouldShowStartOverlay)
        assertEquals(540_000, after.remainingMillis(resumed.activeSession!!))
        assertEquals("読書", after.currentReturnPoint()?.detail)
    }

    @Test
    fun rebootDropsSessionsButKeepsReturnPoint() {
        val clock = TestClock(0)
        val manager = running(clock)
        val state = SessionPersistence.State(1_000L, manager.exportSessions(), manager.currentReturnPoint())
        assertTrue(SessionPersistence.sessionsToRestore(state, 1_000L + 10 * 60_000).isEmpty())
        assertEquals("読書", state.returnPoint?.detail)
    }

    @Test
    fun draftsAreNotRestoredAndExpiredScreensComeBack() {
        val draft = ActiveSession(sessionId = "draft:x", packageName = "x", applicationLabel = "X")
        val presented = ActiveSession(sessionId = "s", packageName = "y", applicationLabel = "Y", timerState = TimerState.EXPIRED_PRESENTED)
        val restored = SessionPersistence.sessionsToRestore(SessionPersistence.State(0, listOf(draft, presented), null), 0)
        assertEquals(listOf(TimerState.EXPIRED_PENDING), restored.map { it.timerState })
    }

    @Test
    fun brokenDataIsIgnored() {
        assertNull(SessionPersistence.decode("v0\t1"))
        assertNull(SessionPersistence.decode(null))
        assertEquals(0, SessionPersistence.decode("v1\t5\nS\tbroken")!!.sessions.size)
    }
}
