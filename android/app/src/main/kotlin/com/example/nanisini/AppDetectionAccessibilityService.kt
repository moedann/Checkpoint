package com.example.nanisini

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent

class AppDetectionAccessibilityService : AccessibilityService() {
    private lateinit var repository: NativeSettingsRepository
    private lateinit var systemStateResolver: SystemStateResolver
    private lateinit var exclusionResolver: ExclusionResolver
    private lateinit var targetAppResolver: TargetAppResolver
    private lateinit var appInfoResolver: AppInfoResolver
    private lateinit var overlayController: OverlayController
    private lateinit var sessionManager: SessionManager
    private lateinit var debouncer: ForegroundAppDebouncer
    private lateinit var historyCoordinator: SessionHistoryCoordinator
    private lateinit var audioFocusController: ModalAudioFocusController
    private lateinit var scheduler: DeadlineScheduler
    private lateinit var timerNotifications: TimerNotificationController
    private val gateQuestionSelector = GateQuestionSelector()
    /** 取り込んだ問題集（JSON v2）の1問をオーバーレイ内の Flutter で出す（D-Q17）。 */
    private lateinit var flutterGate: FlutterQuestionGate
    private val coordinator = OverlayCoordinator()
    private val handler = Handler(Looper.getMainLooper())
    private var safeToShow = true
    private var startProcessing = false
    private var returnOverlaySession: ActiveSession? = null
    private var overlayBackSystemUiGraceUntil = 0L
    private var runningCheckSystemUiGraceUntil = 0L
    /** 開く前の1問を出し終えた下書きセッション。画面を出し直しても同じ回にもう一度出さない。 */
    private val questionHandledDrafts = hashSetOf<String>()
    /** 切替の確認（C-4）で［別の目的で使う］を選んだ下書き。もう確認を出さない。 */
    private val switchHandledDrafts = hashSetOf<String>()

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> enterSafetyState()
                Intent.ACTION_USER_PRESENT, Intent.ACTION_SCREEN_ON -> leaveSafetyState()
                Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> syncTimerNotifications()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        repository = NativeSettingsRepository(applicationContext)
        targetAppResolver = TargetAppResolver(repository)
        systemStateResolver = SystemStateResolver(applicationContext)
        val intelligence = AndroidPackageIntelligence(applicationContext)
        appInfoResolver = AppInfoResolver(applicationContext)
        overlayController = OverlayController(applicationContext) {
            // Predictive Back is dispatched by System UI. Its accessibility event can
            // arrive just after our overlay consumes Back and must not suspend/rebuild it.
            overlayBackSystemUiGraceUntil = SystemElapsedClock.now() + 1_000L
        }
        flutterGate = FlutterQuestionGate(applicationContext, overlayController)
        // 問題集があるときだけ、最初の1問で待たせないよう Flutter を先に起動しておく
        handler.postDelayed({ if (repository.questionPacks.ids().isNotEmpty()) flutterGate.prewarm() }, 2_000L)
        timerNotifications = TimerNotificationController(applicationContext)
        sessionManager = SessionManager(SystemElapsedClock)
        restoreSessions()
        historyCoordinator = SessionHistoryCoordinator(UsageHistoryRepository.create(applicationContext))
        audioFocusController = ModalAudioFocusController(applicationContext)
        debouncer = ForegroundAppDebouncer()
        exclusionResolver = ExclusionResolver(
            packageName, intelligence.homePackages(), intelligence.settingsPackages(), intelligence.cameraPackages(),
            intelligence.calculatorPackages(), intelligence.dialerPackages() + listOfNotNull(intelligence.dialerRolePackage()),
            intelligence.alarmPackages(), intelligence.systemUiPackages(), intelligence.permissionControllerPackage(),
            intelligence.defaultInputMethodPackage(),
            intelligence.installerPackages(),
            intelligence.defaultExcludedPackages(),
        )
        scheduler = DeadlineScheduler(SystemElapsedClock, sessionManager::nearestRunningDeadline, ::onDeadlinesReached)
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON); addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_TIME_CHANGED); addAction(Intent.ACTION_TIMEZONE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(screenReceiver, filter, RECEIVER_NOT_EXPORTED) else @Suppress("DEPRECATION") registerReceiver(screenReceiver, filter)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        event ?: return
        val eventPackage = event.packageName?.toString()?.takeIf { it.isNotBlank() } ?: return
        val changes = if (Build.VERSION.SDK_INT >= 28) event.windowChanges else 0
        val accepted = Build.VERSION.SDK_INT < 28 || ForegroundEventFilter.accept(event.eventType, changes)
        flowLog { "event pkg=$eventPackage type=${event.eventType} changes=$changes accepted=$accepted" }
        if (!accepted) return
        debouncer.submit(ForegroundCandidate(eventPackage, event.className?.toString(), event.eventType, event.windowId, if (Build.VERSION.SDK_INT >= 28) event.windowChanges else 0), ::handleForegroundCandidate)
    }
    override fun onInterrupt() = Unit

    fun applyEnabledTargetApps(packageNames: Set<String>) {
        if (!::sessionManager.isInitialized) return
        sessionManager.snapshot().keys.filterNot(packageNames::contains).forEach { packageName ->
            val session = sessionManager.sessionFor(packageName) ?: return@forEach
            if (::historyCoordinator.isInitialized && historyCoordinator.hasRecord(packageName)) {
                historyCoordinator.checkpoint(session, sessionManager.elapsedMillis(session))
            }
            sessionManager.closeSession(packageName)?.let {
                if (::timerNotifications.isInitialized) timerNotifications.cancel(it.sessionId)
                coordinator.removeSession(it.sessionId)
            }
        }
        if (::overlayController.isInitialized && coordinator.currentModal == ModalOverlay.NONE) {
            dismissAllOverlays()
        }
        if (::scheduler.isInitialized) scheduler.schedule()
    }

    override fun onDestroy() {
        if (::scheduler.isInitialized) scheduler.stop()
        runCatching { unregisterReceiver(screenReceiver) }
        if (::sessionManager.isInitialized && ::historyCoordinator.isInitialized) {
            sessionManager.pauseForegroundSession()?.let { historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
            sessionManager.snapshot().values.forEach { if (historyCoordinator.hasRecord(it.packageName)) historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
            persistSessions()
        }
        if (::debouncer.isInitialized) debouncer.clear()
        dismissAllOverlays()
        if (::audioFocusController.isInitialized) audioFocusController.release()
        // The in-memory sessions cease to be authoritative when the service dies.
        if (::timerNotifications.isInitialized) timerNotifications.cancelAll()
        instance = null
        super.onDestroy()
    }

    private fun handleForegroundCandidate(candidate: ForegroundCandidate) {
        val packageName = candidate.packageName ?: return
        if (!repository.isCheckpointEnabled()) {
            if (::sessionManager.isInitialized) sessionManager.reset()
            if (::timerNotifications.isInitialized) timerNotifications.cancelAll()
            enterSafetyState(); return
        }
        if (repository.readPauseSummary().mode != PauseMode.NONE) {
            if (::sessionManager.isInitialized) sessionManager.reset()
            if (::timerNotifications.isInitialized) timerNotifications.cancelAll()
            enterSafetyState(); return
        }
        val state = systemStateResolver.snapshot()
        val exclusion = exclusionResolver.resolve(candidate, state)
        val info = appInfoResolver.resolve(candidate.packageName)
        repository.setLastDetectedApp(info.label)
        val isTargetApp = targetAppResolver.isTargetApp(packageName)
        repository.setExclusionStatus(
            when {
                exclusion.excluded -> exclusion.reason
                !isTargetApp -> "Checkpoint対象外"
                else -> "Checkpoint対象"
            },
        )

        val criticalSafety = !state.isScreenOn || state.isKeyguardLocked || state.isCallActive ||
            exclusion.reason in setOf("permission controller", "dialer", "alarm")
        if (criticalSafety) { enterSafetyState(); return }
        if (exclusion.reason == "system ui") {
            if (SystemElapsedClock.now() < overlayBackSystemUiGraceUntil) return
            val closingNotificationShade =
                SystemElapsedClock.now() < runningCheckSystemUiGraceUntil &&
                    overlayController.isRunningCheckOverlayShowing()
            if (closingNotificationShade) return
            enterSafetyState()
            return
        }
        safeToShow = true
        // Our own overlay and an IME are transient windows layered over the real
        // foreground app. They must not replace/pause that app's session or timer UI.
        if (exclusion.reason == "self" || exclusion.reason == "ime") return
        // よく開いているアプリの提案用に、除外されないアプリの回数と前面時間を数える（D-057）
        if (exclusion.excluded) repository.usageTally.stop(System.currentTimeMillis())
        else repository.usageTally.enter(packageName, System.currentTimeMillis(), java.time.LocalDate.now().toEpochDay())
        if (exclusion.excluded || !isTargetApp) {
            // 開く前の画面（1問・目的と時間）を、ホーム画面やほかのアプリの上に残さない。下書きは残し、次に開いた時に続きから出す
            if (coordinator.currentModal == ModalOverlay.START && overlayController.isStartOverlayShowing()) {
                flowLog { "leave start overlay for $packageName (${exclusion.reason})" }
                if (::flutterGate.isInitialized) flutterGate.cancelCurrent()
                overlayController.hideStartOverlay()
                audioFocusController.release()
                coordinator.presentationFailed()
            }
            sessionManager.pauseForegroundSession()?.let { historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
            scheduler.schedule()
            syncTimerNotifications()
            return
        }

        val activeWindowPackage = runCatching { rootInActiveWindow?.packageName?.toString() }.getOrNull()
        if (ActiveWindowCheck.contradicts(packageName, activeWindowPackage, this.packageName)) {
            flowLog { "ignore $packageName: active window is $activeWindowPackage" }
            return
        }
        val previous = sessionManager.foregroundPackage()
        val decision = sessionManager.onForegroundAppChanged(packageName, info.label)
        decision.replacedSession?.let { replaced ->
            timerNotifications.cancel(replaced.sessionId)
            if (historyCoordinator.hasRecord(replaced.packageName)) {
                historyCoordinator.sessionFinished(replaced, sessionManager.elapsedMillis(replaced))
            }
            coordinator.removeSession(replaced.sessionId)
        }
        if (previous != null && previous != packageName) sessionManager.sessionFor(previous)?.let { if (historyCoordinator.hasRecord(previous)) historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
        scheduler.schedule()
        syncTimerNotifications()
        if (decision.shouldShowStartOverlay && decision.activeSession != null) {
            val sessionId = decision.activeSession.sessionId
            val sameStartOverlayIsShowing =
                coordinator.currentModal == ModalOverlay.START &&
                    coordinator.currentSessionId == sessionId &&
                    overlayController.isStartOverlayShowing()
            if (!sameStartOverlayIsShowing) {
                showPlan(coordinator.startRequested(sessionId))
            }
        } else {
            if (
                (decision.activeSession?.timerState == TimerState.EXPIRED_PENDING ||
                    decision.activeSession?.timerState == TimerState.EXPIRED_PRESENTED) &&
                !overlayController.isExpirationOverlayShowing()
            ) {
                showPlan(
                    coordinator.expiryRequested(
                        decision.activeSession.sessionId,
                        decision.activeSession.timerDeadlineElapsedRealtime,
                    ),
                )
            } else if (coordinator.currentModal == ModalOverlay.NONE) showPlan(coordinator.resumeAfterSafety())
        }
    }

    private fun onDeadlinesReached() {
        val expiredSessions = sessionManager.expireDueSessions().sortedBy { it.timerDeadlineElapsedRealtime }
        expiredSessions.forEach { expired ->
            timerNotifications.cancelRunning(expired.sessionId)
            timerNotifications.postExpiration(expired)
            if (historyCoordinator.hasRecord(expired.packageName)) historyCoordinator.checkpoint(expired, sessionManager.elapsedMillis(expired))
            coordinator.expiryRequested(expired.sessionId, expired.timerDeadlineElapsedRealtime)
        }
        if (expiredSessions.isNotEmpty()) {
            presentNextExpiredOverlay()
            handler.postDelayed(::presentNextExpiredOverlay, 300L)
            handler.postDelayed(::presentNextExpiredOverlay, 1_000L)
        }
        syncTimerNotifications()
    }

    private fun presentNextExpiredOverlay() {
        if (!safeToShow || overlayController.isExpirationOverlayShowing()) return
        val expired = sessionManager.snapshot().values
            .filter { it.timerState == TimerState.EXPIRED_PENDING || it.timerState == TimerState.EXPIRED_PRESENTED }
            .minByOrNull { it.timerDeadlineElapsedRealtime }
            ?: return
        showPlan(coordinator.expiryRequested(expired.sessionId, expired.timerDeadlineElapsedRealtime))
    }

    private fun showPlan(plan: OverlayPlan) {
        if (!safeToShow) return
        if (plan.modal == ModalOverlay.NONE) {
            audioFocusController.release()
            sessionManager.resumeForegroundUsage()
        } else {
            audioFocusController.acquire()
            sessionManager.suspendForegroundUsage()?.let { if (historyCoordinator.hasRecord(it.packageName)) historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
        }
        // 前面時間方式（D-005）では、止める・再開するたびに最も近い締め切りが変わる
        if (::scheduler.isInitialized) scheduler.schedule()
        syncTimerNotifications()
        when (plan.modal) {
            ModalOverlay.NONE -> { overlayController.hideStartOverlay(); overlayController.hideExpirationOverlay(); overlayController.hideExtensionOverlay(); overlayController.hideReturnPointOverlay() }
            ModalOverlay.START -> showStart(plan.sessionId ?: return)
            ModalOverlay.EXPIRED -> showExpired(plan.sessionId ?: return)
            ModalOverlay.EXTENSION -> showExtension(plan.sessionId ?: return)
            ModalOverlay.RETURN_POINT -> showReturnPoint(plan.sessionId ?: return)
        }
    }

    /**
     * 開く前：まず1問（頻度と使える問題がある時だけ）→答え合わせ→［使う］なら目的と時間（D-018・D-021）。
     * 同じ下書きセッションで画面を出し直す時は、もう問題を出さない。
     */
    private fun showStart(draftSessionId: String) {
        val session = sessionManager.snapshot().values.firstOrNull { it.sessionId == draftSessionId } ?: return
        overlayController.hideExpirationOverlay(); overlayController.hideExtensionOverlay()
        // 別のアプリで利用中のセッションがある時は、問題より先に切替の確認を出す（C-4、CP-05）
        if (draftSessionId !in switchHandledDrafts) {
            sessionManager.continuationCandidate(session.packageName)?.let { showSwitch(session, it, draftSessionId); return }
        }
        val now = System.currentTimeMillis()
        val item = if (draftSessionId !in questionHandledDrafts &&
            repository.getReviewFrequency().shouldAsk(repository.getLastQuestionAskedAt(), now)
        ) nextGateItem() else null
        flowLog { "showStart draft=$draftSessionId item=${item?.javaClass?.simpleName} handled=${draftSessionId in questionHandledDrafts}" }
        if (item == null) { showPurposeStart(session, draftSessionId); return }
        repository.markQuestionAsked(now)
        questionHandledDrafts += draftSessionId
        fun leaveWithoutOpening() {
            forgetDraft(draftSessionId)
            sessionManager.closeSession(session.packageName)?.let { timerNotifications.cancel(it.sessionId) }
            goHome()
            showPlan(coordinator.modalResolved(draftSessionId))
        }
        fun afterQuestion(action: String) = when (action) {
            "study" -> { repository.recordStudyChosen(); leaveWithoutOpening() }
            "skip" -> leaveWithoutOpening()
            else -> showPurposeStart(session, draftSessionId)
        }
        val appInfo = appInfoResolver.resolve(session.packageName)
        val shown = when (item) {
            is GateItem.Legacy -> overlayController.showQuestionFirstOverlay(
                appInfo,
                item.question,
                repository::recordReviewAnswer,
                onStudy = { afterQuestion("study") },
                onUse = { afterQuestion("use") },
                onSkip = { afterQuestion("skip") },
            )
            is GateItem.Pack -> showPackQuestion(appInfo, item.unit) { action -> afterQuestion(action) }
            is GateItem.Generated -> showGateQuestion(appInfo, item.payload) { action -> afterQuestion(action) }
        }
        if (!shown) { questionHandledDrafts -= draftSessionId; showPurposeStart(session, draftSessionId) }
    }

    /**
     * 開く前に出す1つ（文字問題か、取り込んだ問題集の出題単位）。1問だけ（D-039）。
     * どちらもなく「頭の回転」を選んでいる時は、計算の1問をその場で作る（D-059）。
     */
    private fun nextGateItem(): GateItem? =
        gateQuestionSelector.select(repository.getEligibleReviewQuestions(), repository.getEligiblePackUnits(), 1).firstOrNull()
            ?: if (repository.getGoalKind() == "brain") GateItem.Generated(BrainQuestions.payload()) else null

    /**
     * 取り込んだ問題集の出題単位を、オーバーレイ内の Flutter で出す（D-Q17）。
     * 1問 → 答え合わせ → このあとは？（勉強を続ける／使う／今は開かない）。
     * 読み込めない・表示できない時は止めずに目的と時間へ進む（false を返す、または use で終える）。
     */
    private fun showPackQuestion(appInfo: AppDisplayInfo, unit: PackUnitRef, onDone: (String) -> Unit): Boolean {
        val payload = repository.questionPacks.unitPayload(unit) ?: return false
        return showGateQuestion(appInfo, payload, onDone)
    }

    private fun showGateQuestion(appInfo: AppDisplayInfo, payload: String, onDone: (String) -> Unit): Boolean =
        flutterGate.show(
            payload = payload,
            purposeText = "",
            appLabel = appInfo.label,
            finishLabel = "このあとを選ぶ",
            onResults = { packId, outcomes -> repository.recordQuestionPackResults(packId, outcomes) },
            onDone = onDone,
            onError = { reason -> flowLog { "pack question failed: $reason" }; onDone("use") },
        )

    private fun dismissAllOverlays() {
        if (::flutterGate.isInitialized) flutterGate.cancelCurrent()
        if (::overlayController.isInitialized) overlayController.dismissAll()
    }

    /**
     * ホーム画面へ。ホームボタンの操作（GLOBAL_ACTION_HOME）を送ると、YouTube などは
     * 「ユーザーが離れた」と受け取って小さい画面で再生を続けるため、ユーザー操作でない印を付けてホームを開く。
     * 開けない時だけ従来の操作に戻す（実機確認 2026-11-17 の指摘2）。
     */
    private fun goHome() {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
        if (runCatching { startActivity(intent) }.isFailure) performGlobalAction(GLOBAL_ACTION_HOME)
    }

    /** デバッグ版だけ、流れを logcat に出す（パッケージ名・イベントの種類だけ。画面の文字は出さない）。 */
    private val debuggable by lazy { applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0 }
    private fun flowLog(message: () -> String) {
        if (debuggable) android.util.Log.d("CheckpointFlow", message())
    }

    private fun forgetDraft(draftSessionId: String) {
        questionHandledDrafts -= draftSessionId
        switchHandledDrafts -= draftSessionId
    }

    /**
     * 切替の確認（C-4、CP-05〜07）。
     * - 続きとして使う：セッションを開いたアプリへ移す。目的・戻る場所・残り時間を引き継ぎ、問題は出さない（CP-06）。
     * - 別の目的で使う：前のセッションを終えてから、ふつうの開く前の流れ（1問→目的と時間）へ（CP-07）。
     * - 今は開かない：HOME へ。前のセッションは止まったまま残る。
     */
    private fun showSwitch(draft: ActiveSession, running: ActiveSession, draftSessionId: String) {
        val appInfo = appInfoResolver.resolve(draft.packageName)
        val place = running.nextActionDetail?.takeIf { it.isNotBlank() } ?: running.currentActivityDetail?.takeIf { it.isNotBlank() }
            ?: running.currentActivityCategoryName
        val shown = overlayController.showSwitchOverlay(
            appInfo, running, place, sessionManager.remainingMillis(running),
            onContinue = {
                val label = appInfo.label.ifBlank { draft.applicationLabel }
                val moved = sessionManager.continueIn(running.sessionId, draft.packageName, label)
                if (moved == null) {
                    // 確認の間に前のセッションが終わっていた：ふつうの流れへ
                    switchHandledDrafts += draftSessionId; showStart(draftSessionId); return@showSwitchOverlay
                }
                historyCoordinator.moveRecord(running.packageName, draft.packageName)
                forgetDraft(draftSessionId)
                showPlan(coordinator.modalResolved(draftSessionId))
            },
            onNewPurpose = {
                sessionManager.completeSession(running.packageName)?.let { closed ->
                    timerNotifications.cancel(closed.sessionId)
                    if (historyCoordinator.hasRecord(running.packageName)) historyCoordinator.sessionFinished(closed, sessionManager.elapsedMillis(closed))
                }
                coordinator.removeSession(running.sessionId)
                syncTimerNotifications()
                switchHandledDrafts += draftSessionId
                showStart(draftSessionId)
            },
            onSkip = {
                forgetDraft(draftSessionId)
                sessionManager.closeSession(draft.packageName)?.let { timerNotifications.cancel(it.sessionId) }
                goHome()
                showPlan(coordinator.modalResolved(draftSessionId))
            },
        )
        if (!shown) { switchHandledDrafts += draftSessionId; showStart(draftSessionId) }
    }

    private fun showPurposeStart(session: ActiveSession, draftSessionId: String) {
        val shown = overlayController.showStartOverlay(session, appInfoResolver.resolve(session.packageName), repository.getPurposeCategories(), repository.getPurposeItems(), repository.getActivityCategories(), repository.getRecentActivityDetails(), sessionManager.currentReturnPoint(), examName = repository.getJourneyGoal().examName, onStart = { draft ->
            if (startProcessing) return@showStartOverlay
            startProcessing = true
            try {
                repository.recordActivityDetail(draft.currentActivityDetail.orEmpty())
                forgetDraft(draftSessionId)
                startSessionFromDraft(draft, draftSessionId)
            } finally { startProcessing = false }
        }, onCancel = {
            forgetDraft(draftSessionId)
            sessionManager.closeSession(session.packageName)?.let { timerNotifications.cancel(it.sessionId) }
            goHome()
            showPlan(coordinator.modalResolved(draftSessionId))
        })
        if (!shown) { forgetDraft(draftSessionId); sessionManager.closeSession(session.packageName); showPlan(coordinator.modalResolved(draftSessionId)) }
    }

    /** 目的と時間が決まったらセッションを始める。問題は開く前（showStart）だけで出す。 */
    private fun startSessionFromDraft(draft: SessionDraft, draftSessionId: String) {
        val active = sessionManager.startSession(draft)
        timerNotifications.cancelExpiration(active.sessionId)
        if (!historyCoordinator.hasRecord(active.packageName)) historyCoordinator.sessionStarted(active)
        showPlan(coordinator.modalResolved(draftSessionId))
        scheduler.schedule()
    }

    private fun showExpired(sessionId: String) {
        val session = sessionManager.sessionById(sessionId) ?: run { showPlan(coordinator.modalResolved(sessionId)); return }
        // 時間切れの時は問題を出さない（D-014後半、UI設計 v0.2 C-5）。
        overlayController.hideStartOverlay(); overlayController.hideRunningCheckOverlay(); overlayController.hideExtensionOverlay()
        /** 達成・脱線：セッションを終え、チェックポイントに戻る画面へ（D-011・D-013）。 */
        fun finishAndShowReturnPoint(achieved: Boolean) {
            overlayController.hideExpirationOverlay()
            val closed = if (achieved) sessionManager.completeSession(session.packageName) else sessionManager.abandonSession(session.packageName)
            timerNotifications.cancel(sessionId); syncTimerNotifications()
            closed?.let { historyCoordinator.sessionFinished(it, sessionManager.elapsedMillis(it)) }
            repository.recordReturnChosen()
            coordinator.removeSession(sessionId)
            returnOverlaySession = closed ?: session.copy(
                purposeSessionState = if (achieved) PurposeSessionState.COMPLETED else PurposeSessionState.ABANDONED,
            )
            showPlan(coordinator.returnPointRequested(sessionId))
        }
        val shown = overlayController.showExpirationOverlay(
            session,
            appInfoResolver.resolve(session.packageName),
            onAchieved = { finishAndShowReturnPoint(achieved = true) },
            onExtend = { minutes ->
                // まだ必要：同じ目的のまま延長する。問題は出さない（D-011・D-014後半）。
                overlayController.hideExpirationOverlay()
                val draft = SessionDraft(
                    packageName = session.packageName,
                    applicationLabel = session.applicationLabel,
                    purposeCategoryId = session.purposeCategoryId,
                    purposeItemId = session.purposeItemId,
                    purposeText = session.purposeText,
                    durationMillis = minutes * 60_000L,
                    currentActivityCategoryId = session.currentActivityCategoryId,
                    currentActivityCategoryName = session.currentActivityCategoryName,
                    currentActivityDetail = session.currentActivityDetail,
                    nextActionDetail = session.nextActionDetail,
                )
                historyCoordinator.extensionStarted(sessionManager.elapsedMillis(session), draft)
                sessionManager.extendSession(draft)
                timerNotifications.cancelExpiration(sessionId)
                coordinator.removeSession(sessionId)
                showPlan(coordinator.modalResolved(sessionId)); scheduler.schedule()
            },
            onDerailed = { finishAndShowReturnPoint(achieved = false) },
        )
        if (shown) sessionManager.markExpiredPresented(sessionId) else { sessionManager.markExpiredPending(sessionId); coordinator.presentationFailed() }
    }

    private fun showReturnPoint(sessionId: String) {
        val finished = returnOverlaySession ?: run { showPlan(coordinator.modalResolved(sessionId)); return }
        fun done(openApp: Boolean) {
            returnOverlaySession = null
            sessionManager.clearReturnPoint()
            dismissAllOverlays()
            coordinator.removeSession(sessionId)
            goHome()
            if (openApp) {
                // 戻って1問解く：このアプリのホームを開く（v0.2 §4.4）
                packageManager.getLaunchIntentForPackage(packageName)?.let {
                    it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                    runCatching { startActivity(it) }
                }
            }
            showPlan(coordinator.modalResolved(sessionId))
        }
        val shown = overlayController.showReturnPointOverlay(
            ReturnPoint(finished.currentActivityCategoryId, finished.currentActivityCategoryName, finished.nextActionDetail ?: finished.currentActivityDetail.orEmpty()),
            finished.purposeSessionState == PurposeSessionState.COMPLETED,
            onClose = { done(openApp = false) },
            onSolve = { done(openApp = true) },
        )
        if (!shown) {
            // 出せなかった時は戻る場所の提示を諦めて HOME へ（従来の「戻る」と同じ結果）
            returnOverlaySession = null
            coordinator.presentationFailed()
            goHome()
        }
    }

    private fun showExtension(sessionId: String) {
        val session = sessionManager.sessionById(sessionId) ?: return
        overlayController.hideExpirationOverlay()
        val shown = overlayController.showExtensionOverlay(
            session,
            appInfoResolver.resolve(session.packageName),
            repository.getPurposeCategories(),
            repository.getPurposeItems(),
            onExtend = { draft ->
                // 延長は時間切れの続きなので問題を出さない（D-014後半）。
                historyCoordinator.extensionStarted(sessionManager.elapsedMillis(session), draft)
                sessionManager.extendSession(draft)
                timerNotifications.cancelExpiration(sessionId)
                coordinator.removeSession(sessionId)
                showPlan(coordinator.modalResolved(sessionId)); scheduler.schedule()
            },
            onClose = {
                val wasForeground = sessionManager.foregroundPackage() == session.packageName
                dismissAllOverlays()
                val closed = sessionManager.closeSession(session.packageName) ?: session
                timerNotifications.cancel(closed.sessionId)
                syncTimerNotifications()
                historyCoordinator.sessionFinished(closed, sessionManager.elapsedMillis(closed))
                coordinator.removeSession(sessionId)
                if (wasForeground) goHome()
                showPlan(coordinator.modalResolved(sessionId)); scheduler.schedule()
            },
        )
        if (!shown) { sessionManager.markExpiredPending(sessionId); coordinator.presentationFailed() }
    }

    private fun syncTimerNotifications() {
        timerNotifications.sync(sessionManager.snapshot().values)
        persistSessions()
    }

    private fun bootWallClock(): Long = System.currentTimeMillis() - android.os.SystemClock.elapsedRealtime()

    /** 利用中のセッションと戻る場所を保存する（D-008）。状態が変わるたびに呼ばれる。 */
    private fun persistSessions() {
        if (!::sessionManager.isInitialized || !::repository.isInitialized) return
        runCatching {
            repository.saveSessionState(SessionPersistence.encode(
                SessionPersistence.State(bootWallClock(), sessionManager.exportSessions(), sessionManager.currentReturnPoint()),
            ))
        }
    }

    /** サービスの作り直し後に戻す。再起動をまたいだ時はセッションを戻さず、戻る場所だけ戻す（D-008）。 */
    private fun restoreSessions() {
        val state = SessionPersistence.decode(repository.getSessionState()) ?: return
        sessionManager.restore(SessionPersistence.sessionsToRestore(state, bootWallClock()), state.returnPoint)
    }

    fun activeSessionSummary(): Map<String, Any?>? {
        if (!::sessionManager.isInitialized) return null
        val session = sessionManager.activeSession()?.takeIf { it.timerState == TimerState.RUNNING } ?: return null
        return mapOf(
            "applicationLabel" to session.applicationLabel,
            "purposeText" to session.purposeText.orEmpty(),
            "remainingMillis" to sessionManager.remainingMillis(session),
            "returnPoint" to session.nextActionDetail.orEmpty(),
        )
    }

    fun showRunningSessionCheck(sessionId: String) {
        if (!::sessionManager.isInitialized || !::overlayController.isInitialized) return
        if (Build.VERSION.SDK_INT >= 31) {
            performGlobalAction(GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE)
        } else {
            performGlobalAction(GLOBAL_ACTION_BACK)
        }
        handler.postDelayed({
            val session = sessionManager.sessionById(sessionId)
                ?.takeIf { it.timerState == TimerState.RUNNING }
                ?: return@postDelayed
            val shown = overlayController.showRunningCheckOverlay(
                session = session,
                appInfo = appInfoResolver.resolve(session.packageName),
                remainingMillis = sessionManager.remainingMillis(session),
                onNext = {
                    overlayController.hideRunningCheckOverlay()
                    val closed = sessionManager.completeSession(session.packageName)
                    timerNotifications.cancel(sessionId)
                    closed?.let { historyCoordinator.sessionFinished(it, sessionManager.elapsedMillis(it)) }
                    coordinator.removeSession(sessionId)
                    syncTimerNotifications()
                    scheduler.schedule()
                    goHome()
                },
                onContinue = {
                    overlayController.hideRunningCheckOverlay()
                    val launchIntent = packageManager.getLaunchIntentForPackage(session.packageName)
                    launchIntent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                    if (launchIntent != null) startActivity(launchIntent) else performGlobalAction(GLOBAL_ACTION_BACK)
                },
            )
            runningCheckSystemUiGraceUntil = if (shown) SystemElapsedClock.now() + 1_500L else 0L
            if (!shown) {
                val launchIntent = packageManager.getLaunchIntentForPackage(session.packageName)
                launchIntent?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                if (launchIntent != null) startActivity(launchIntent)
            }
        }, 450L)
    }

    private fun enterSafetyState() {
        safeToShow = false
        if (::repository.isInitialized) repository.usageTally.stop(System.currentTimeMillis())
        sessionManager.pauseForegroundSession()?.let { if (historyCoordinator.hasRecord(it.packageName)) historyCoordinator.checkpoint(it, sessionManager.elapsedMillis(it)) }
        if (::scheduler.isInitialized) scheduler.schedule()
        if (::timerNotifications.isInitialized) syncTimerNotifications()
        coordinator.suspendForSafety()
        audioFocusController.release()
        dismissAllOverlays()
    }
    private fun leaveSafetyState() {
        val state = systemStateResolver.snapshot()
        if (!state.isScreenOn || state.isKeyguardLocked || state.isCallActive) return
        safeToShow = true
        onDeadlinesReached()
        showPlan(coordinator.resumeAfterSafety())
        presentNextExpiredOverlay()
    }

    fun showDiagnosticOverlay() = Unit

    companion object {
        @Volatile var instance: AppDetectionAccessibilityService? = null; private set
        val isRunning get() = instance != null
        fun current(): AppDetectionAccessibilityService? = instance
    }
}
