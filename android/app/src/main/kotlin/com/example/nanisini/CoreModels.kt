package com.example.nanisini

data class PurposeCategoryModel(
    val id: String,
    val name: String,
    val displayOrder: Int,
    val isDefault: Boolean,
)

data class PurposeItemModel(
    val id: String,
    val categoryId: String,
    val label: String,
    val isDefault: Boolean,
    val createdAt: Long,
)

data class ActivityCategoryModel(
    val id: String,
    val name: String,
    val displayOrder: Int,
    val isDefault: Boolean,
)

data class ReviewQuestionModel(
    val id: String,
    val bookId: String,
    val question: String,
    val answer: String,
    val createdAt: Long,
    val updatedAt: Long,
    val isEnabled: Boolean,
    val answerCount: Int = 0,
    val correctCount: Int = 0,
    /** 直近の回答が正解か。null は未回答（UI設計 v0.2 §2「理解できた」）。 */
    val lastCorrect: Boolean? = null,
)

/** めざす検定と試験日（任意、yyyy-MM-dd）。UI設計 v0.2 §2。 */
data class JourneyGoalModel(
    val examName: String,
    val examDate: String,
    /** 試験を決めた日（yyyy-MM-dd）。ホームの道のふもと（D-052）。検定か試験日を変えた日に更新する。 */
    val startedOn: String = "",
)

/** 1回の回答。画面の文章は含めず、問題IDと正誤と時刻だけを持つ。 */
data class StudyAnswerEntry(
    val answeredAt: Long,
    val questionId: String,
    val correct: Boolean,
)

data class QuestionBookModel(
    val id: String,
    val title: String,
    val createdAt: Long,
    val updatedAt: Long,
)

data class PermissionSnapshot(
    val accessibilityEnabled: Boolean,
    val overlayEnabled: Boolean,
    val serviceRunning: Boolean,
    val lastDetectedApp: String,
    val exclusionStatus: String,
    val timerNotificationsEnabled: Boolean,
    val liveUpdateStatus: String,
)

data class PauseSnapshot(
    val mode: PauseMode,
    val untilElapsedRealtime: Long?,
    val description: String,
)

enum class PauseMode {
    NONE,
    TEMPORARY,
    UNTIL_NEXT_OPEN,
}

data class PrivacyConfiguration(
    val summary: String,
)

data class AppStateSnapshot(
    val introAccepted: Boolean,
    val checkpointEnabled: Boolean = true,
    val reviewCaptchaEnabled: Boolean = true,
    val reviewFrequency: String = ReviewFrequency.EVERY_30_MIN.name,
    val versionName: String = "1.0.0",
    val permissionSummary: PermissionSnapshot,
    val pauseSummary: PauseSnapshot,
    val purposeCategories: List<PurposeCategoryModel>,
    val purposeItems: List<PurposeItemModel>,
    val activityCategories: List<ActivityCategoryModel>,
    val questionBooks: List<QuestionBookModel>,
    val reviewQuestions: List<ReviewQuestionModel>,
    val selectedQuestionBookIds: Set<String>,
    val reviewQuestionCount: Int,
    val privacyConfiguration: PrivacyConfiguration,
    val journey: JourneyGoalModel = JourneyGoalModel("", ""),
    val studyLog: List<StudyAnswerEntry> = emptyList(),
    /** 時間切れで［戻る］を選んだ時刻（旅の記録の「戻ると選んだ」）。 */
    val returnedAt: List<Long> = emptyList(),
    /** 開く前の1問のあと［勉強を続ける］を選んだ時刻（D-053）。 */
    val studyChosenAt: List<Long> = emptyList(),
    /** 取り込んだ問題集（JSON v2）の一覧。 */
    val questionPacks: List<QuestionPackSummaryModel> = emptyList(),
    /** 取り込んだ問題集を冊子・問題の形にしたもの（旅の道、D-048）。旧形式とは別の一覧。 */
    val packBooks: List<QuestionBookModel> = emptyList(),
    val packQuestions: List<ReviewQuestionModel> = emptyList(),
)

data class SystemStateSnapshot(
    val isKeyguardLocked: Boolean,
    val isScreenOn: Boolean,
    val isCallActive: Boolean,
    val isImeForeground: Boolean,
)

data class ForegroundCandidate(
    val packageName: String?,
    val className: String?,
    val eventType: Int,
    val windowId: Int,
    val windowChanges: Int,
)

enum class TimerState {
    INPUT_REQUIRED,
    RUNNING,
    EXPIRED_PENDING,
    EXPIRED_PRESENTED,
    EXTENSION_INPUT,
    CLOSED,
}

enum class PurposeSessionState { ACTIVE, EXPIRED, COMPLETED, ABANDONED }

data class ReturnPoint(
    val categoryId: String?,
    val category: String?,
    val detail: String,
)

data class ActiveSession(
    val sessionId: String = "draft",
    val packageName: String,
    val applicationLabel: String,
    val purposeCategoryId: String? = null,
    val purposeItemId: String? = null,
    val purposeText: String? = null,
    val timerStartedElapsedRealtime: Long = 0L,
    val timerDurationMillis: Long = 0L,
    val timerDeadlineElapsedRealtime: Long = 0L,
    val actualForegroundUsageMillis: Long = 0L,
    val segmentActualUsageMillis: Long = 0L,
    val currentActivityCategoryId: String? = null,
    val currentActivityCategoryName: String? = null,
    val currentActivityDetail: String? = null,
    val timerState: TimerState = TimerState.INPUT_REQUIRED,
    val isForeground: Boolean = false,
    val foregroundStartedElapsedRealtime: Long? = null,
    val extensionCount: Int = 0,
    val purposeSessionState: PurposeSessionState = PurposeSessionState.ACTIVE,
    val nextActionDetail: String? = null,
)

val ActiveSession.durationMillis: Long get() = timerDurationMillis

data class SessionDraft(
    var packageName: String = "",
    var applicationLabel: String = "",
    var purposeCategoryId: String? = null,
    var purposeItemId: String? = null,
    var purposeText: String? = null,
    var durationMillis: Long = 0L,
    var currentActivityCategoryId: String? = null,
    var currentActivityCategoryName: String? = null,
    var currentActivityDetail: String? = null,
    var nextActionDetail: String? = null,
)

data class ExclusionDecision(
    val excluded: Boolean,
    val reason: String,
)

data class SessionDecision(
    val activeSession: ActiveSession?,
    val shouldShowStartOverlay: Boolean,
    val shouldShowExpirationOverlay: Boolean,
    val shouldShowExtensionOverlay: Boolean,
    val shouldHideAll: Boolean,
    val replacedSession: ActiveSession? = null,
)
