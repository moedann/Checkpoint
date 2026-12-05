package com.example.nanisini

import android.app.Activity
import android.Manifest
import android.os.Build
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.provider.Settings
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import java.io.ByteArrayOutputStream
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class FlutterBridge(
    private val activity: Activity,
    private val repository: NativeSettingsRepository,
) : MethodChannel.MethodCallHandler {
    private val historyRepository = UsageHistoryRepository.create(activity.applicationContext)
    val packFilePicker = QuestionPackFilePicker(activity)
    // App enumeration and icon PNG conversion are expensive. Reuse the result
    // instead of rebuilding and retransferring it on every activity resume.
    private val launcherApps: Map<String, android.content.pm.ResolveInfo> by lazy(LazyThreadSafetyMode.NONE) {
        activity.packageManager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .associateBy { it.activityInfo.packageName }
    }
    private val appEntryCache = mutableMapOf<String, Map<String, Any?>>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getAppState" -> result.success(repository.loadState(permissionChecker(), AppDetectionAccessibilityService.isRunning, repository.getLastDetectedApp(), repository.getExclusionStatus(), AppDetectionAccessibilityService::class.java.name).toMap() + mapOf(
                    "targetApps" to targetAppEntries(),
                    "suggestedApps" to suggestedApps(),
                    "activeSession" to AppDetectionAccessibilityService.current()?.activeSessionSummary(),
                ))
                "getMonthlyDashboard" -> {
                    val now = java.time.YearMonth.now()
                    val year = call.argument<Number>("year")?.toInt() ?: now.year
                    val month = call.argument<Number>("month")?.toInt() ?: now.monthValue
                    historyRepository.loadDashboard(year, month) { dashboard ->
                        activity.runOnUiThread {
                            dashboard.fold(
                                onSuccess = { result.success(it.toMap()) },
                                onFailure = { result.error("dashboard_error", it.message, null) },
                            )
                        }
                    }
                }
                "getTodayDashboard" -> historyRepository.loadTodayDashboard { dashboard ->
                    activity.runOnUiThread {
                        dashboard.fold(
                            onSuccess = { result.success(it.toMap()) },
                            onFailure = { result.error("today_error", it.message, null) },
                        )
                    }
                }
                "deleteUsageHistory" -> historyRepository.deleteHistory {
                    repository.clearReturnLog()
                    repository.usageTally.clear()
                    activity.runOnUiThread { result.success(null) }
                }
                "deleteAllData" -> historyRepository.deleteHistory {
                    repository.clearAllSettings()
                    activity.runOnUiThread { result.success(null) }
                }
                "loadStartApps" -> result.success(loadStartApps())
                "openUsageAccessSettings" -> { openUsageAccessSettings(); result.success(null) }
                "shareText" -> { result.success(shareText(call.argument<String>("text").orEmpty())) }
                "setGoalKind" -> { repository.setGoalKind(call.argument<String>("kind").orEmpty()); result.success(null) }
                "acceptIntro" -> {
                    repository.markIntroAccepted()
                    result.success(null)
                }
                "openAccessibilitySettings" -> {
                    // Pixel builds protect ACCESSIBILITY_DETAILS_SETTINGS with the
                    // signature-only OPEN_ACCESSIBILITY_DETAILS_SETTINGS permission.
                    // Third-party apps must open the public accessibility list.
                    activity.startActivity(
                        Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }
                "openOverlaySettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${activity.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= 33) {
                        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_PERMISSION_REQUEST)
                    }
                    result.success(null)
                }
                "openNotificationSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
                    })
                    result.success(null)
                }
                "pauseForMinutes" -> {
                    val minutes = (call.argument<Number>("minutes")?.toInt() ?: 15).coerceAtLeast(1)
                    repository.pauseForMinutes(minutes)
                    result.success(null)
                }
                "pauseUntilNextAppOpen" -> {
                    repository.pauseUntilNextAppOpen()
                    result.success(null)
                }
                "resumeFeature" -> {
                    repository.resumeFeature()
                    result.success(null)
                }
                "setCheckpointEnabled" -> { repository.setCheckpointEnabled(call.argument<Boolean>("enabled") ?: true); result.success(null) }
                "setReviewCaptchaEnabled" -> { repository.setReviewCaptchaEnabled(call.argument<Boolean>("enabled") ?: true); result.success(null) }
                "setEnabledTargetPackages" -> {
                    val packages = call.argument<List<String>>("packageNames").orEmpty().toSet()
                    val installedPackages = launcherApps.keys
                    // The UI intentionally omits uninstalled candidates. Preserve their
                    // existing defaults/settings when the user edits visible switches.
                    val enabled = (repository.getEnabledTargetPackages() - installedPackages) +
                        packages.intersect(installedPackages)
                    repository.setEnabledTargetPackages(enabled)
                    AppDetectionAccessibilityService.current()?.applyEnabledTargetApps(enabled)
                    result.success(null)
                }
                "runOverlayTest" -> {
                    AppDetectionAccessibilityService.current()?.showDiagnosticOverlay()
                    result.success(null)
                }
                "addPurposeItem" -> {
                    val categoryId = call.argument<String>("categoryId").orEmpty()
                    val label = call.argument<String>("label").orEmpty()
                    result.success(repository.addPurposeItem(categoryId, label))
                }
                "updatePurposeItem" -> {
                    val item = call.arguments as? Map<String, Any?>
                    result.success(repository.updatePurposeItem(item?.toPurposeItemModel() ?: error("missing item")))
                }
                "deletePurposeItem" -> {
                    result.success(repository.deletePurposeItem(call.argument<String>("id").orEmpty()))
                }
                "addActivityCategory" -> {
                    result.success(repository.addActivityCategory(call.argument<String>("name").orEmpty()))
                }
                "updateActivityCategory" -> {
                    val item = call.arguments as? Map<String, Any?>
                    result.success(repository.updateActivityCategory(item?.toActivityCategoryModel() ?: error("missing item")))
                }
                "deleteActivityCategory" -> {
                    result.success(repository.deleteActivityCategory(call.argument<String>("id").orEmpty()))
                }
                "addReviewQuestion" -> result.success(
                    repository.addReviewQuestion(call.argument<String>("bookId").orEmpty(), call.argument<String>("question").orEmpty(), call.argument<String>("answer").orEmpty()) != null,
                )
                "addReviewQuestions" -> {
                    val items = call.argument<List<Map<String, Any?>>>("items").orEmpty().map {
                        it["question"].toString() to it["answer"].toString()
                    }
                    result.success(repository.addReviewQuestions(call.argument<String>("bookId").orEmpty(), items))
                }
                "updateReviewQuestion" -> {
                    val item = call.arguments as? Map<String, Any?> ?: error("missing item")
                    result.success(repository.updateReviewQuestion(item.toReviewQuestionModel()))
                }
                "deleteReviewQuestion" -> result.success(repository.deleteReviewQuestion(call.argument<String>("id").orEmpty()))
                "addQuestionBook" -> result.success(repository.addQuestionBook(call.argument<String>("title").orEmpty()) != null)
                "updateQuestionBook" -> result.success(repository.updateQuestionBook(call.argument<String>("id").orEmpty(), call.argument<String>("title").orEmpty()))
                "deleteQuestionBook" -> result.success(repository.deleteQuestionBook(call.argument<String>("id").orEmpty()))
                "setSelectedQuestionBookIds" -> { repository.setSelectedQuestionBookIds(call.argument<List<String>>("ids").orEmpty().toSet()); result.success(null) }
                "setReviewQuestionCount" -> { repository.setReviewQuestionCount(call.argument<Number>("count")?.toInt() ?: 1); result.success(null) }
                "recordReviewAnswer" -> { repository.recordReviewAnswer(call.argument<String>("id").orEmpty(), call.argument<Boolean>("correct") ?: false); result.success(null) }
                "setReviewFrequency" -> { ReviewFrequency.parse(call.argument<String>("frequency"))?.let(repository::setReviewFrequency); result.success(null) }
                "pickQuestionPackFile" -> packFilePicker.pick(call.argument<Number>("maxBytes")?.toInt() ?: 0, result)
                "addQuestionPack" -> result.success(
                    repository.addQuestionPack(
                        call.argument<String>("title").orEmpty(),
                        call.argument<String>("exam").orEmpty(),
                        call.argument<Number>("questionCount")?.toInt() ?: 0,
                        call.argument<String>("json").orEmpty(),
                    ),
                )
                "getQuestionPackJson" -> result.success(repository.questionPacks.json(call.argument<String>("id").orEmpty()))
                "deleteQuestionPack" -> result.success(repository.deleteQuestionPack(call.argument<String>("id").orEmpty()))
                "getQuestionPackStats" -> result.success(
                    repository.questionPacks.stats(call.argument<String>("id").orEmpty())
                        .mapValues { (_, v) -> mapOf("answerCount" to v.first, "correctCount" to v.second) },
                )
                "recordQuestionPackResults" -> {
                    repository.recordQuestionPackResults(call.argument<String>("packId").orEmpty(), call.argument<Map<String, String>>("outcomes").orEmpty())
                    result.success(null)
                }
                "setJourneyGoal" -> { repository.setJourneyGoal(call.argument<String>("examName").orEmpty(), call.argument<String>("examDate").orEmpty()); result.success(null) }
                else -> result.notImplemented()
            }
        } catch (exception: Exception) {
            result.error("bridge_error", exception.message, null)
        }
    }

    private fun permissionChecker(): PermissionChecker = PermissionChecker(activity.applicationContext)

    private fun appEntry(packageName: String): Map<String, Any?>? = appEntryCache[packageName] ?: run {
        val info = launcherApps[packageName] ?: return null
        val pm = activity.packageManager
        val fallback = SupportedTargetApps.all.firstOrNull { it.packageName == packageName }?.displayName ?: packageName
        mapOf<String, Any?>(
            "packageName" to packageName,
            "label" to info.loadLabel(pm).toString().ifBlank { fallback },
            "icon" to drawableToPng(info.loadIcon(pm)),
        ).also { appEntryCache[packageName] = it }
    }

    /** 守るアプリ：固定の一覧と、提案から足したアプリのうち端末に入っているもの（D-057）。 */
    private fun targetAppEntries(): List<Map<String, Any?>> {
        val enabled = repository.getEnabledTargetPackages()
        return (SupportedTargetApps.packageNames + enabled).mapNotNull { pkg -> appEntry(pkg)?.plus("enabled" to (pkg in enabled)) }
            .sortedBy { (it["label"] as String).lowercase() }
    }

    /** よく開いているアプリの提案（D-057）。守っているもの・このアプリ・用事のアプリ（地図・仕事効率化）は出さない。 */
    private fun suggestedApps(): List<Map<String, Any?>> {
        val enabled = repository.getEnabledTargetPackages()
        val pm = activity.packageManager
        fun utility(pkg: String) = runCatching { pm.getApplicationInfo(pkg, 0).category }.getOrNull()
            ?.let { it == ApplicationInfo.CATEGORY_MAPS || it == ApplicationInfo.CATEGORY_PRODUCTIVITY } ?: false
        return repository.usageTally.suggest(java.time.LocalDate.now().toEpochDay(), exclude = { pkg ->
            pkg in enabled || pkg == activity.packageName || pkg !in launcherApps || utility(pkg)
        }).mapNotNull { s -> appEntry(s.packageName)?.plus(mapOf("opens" to s.opens, "minutes" to s.minutes)) }
    }

    private fun hasUsageAccess(): Boolean {
        val ops = activity.getSystemService(android.content.Context.APP_OPS_SERVICE) as android.app.AppOpsManager
        @Suppress("DEPRECATION")
        val mode = ops.checkOpNoThrow(android.app.AppOpsManager.OPSTR_GET_USAGE_STATS, android.os.Process.myUid(), activity.packageName)
        return mode == android.app.AppOpsManager.MODE_ALLOWED
    }

    /**
     * 作問プロンプトを、ユーザーが選んだアプリ（ChatGPT・Gemini・Claude など）へ渡す（D-059）。
     * Android 標準の共有画面を開くだけで、このアプリから外へ送ることはしない。開けなければ false。
     */
    private fun shareText(text: String): Boolean = runCatching {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        activity.startActivity(Intent.createChooser(send, "問題を作るAIを選ぶ"))
        true
    }.getOrDefault(false)

    private fun openUsageAccessSettings() {
        val withPackage = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${activity.packageName}"))
        if (runCatching { activity.startActivity(withPackage) }.isFailure) activity.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
    }

    /** はじめの画面の守るアプリ（D-058）。使用状況を読めれば直近7日の前面時間で並べる。 */
    private fun loadStartApps(): Map<String, Any?> {
        val access = hasUsageAccess()
        val minutes: Map<String, Int> = if (!access) emptyMap() else runCatching {
            val usm = activity.getSystemService(android.content.Context.USAGE_STATS_SERVICE) as android.app.usage.UsageStatsManager
            val end = System.currentTimeMillis()
            usm.queryAndAggregateUsageStats(end - 7L * 24 * 60 * 60_000L, end)
                .mapValues { (it.value.totalTimeInForeground / 60_000L).toInt() }
        }.getOrDefault(emptyMap())
        val pm = activity.packageManager
        val candidates = launcherApps.keys.map { pkg ->
            val category = runCatching { pm.getApplicationInfo(pkg, 0).category }.getOrDefault(ApplicationInfo.CATEGORY_UNDEFINED)
            StartAppPicker.Candidate(pkg, if (access) minutes[pkg] ?: 0 else null, category)
        }
        val picks = StartAppPicker.pick(candidates, activity.packageName, SupportedTargetApps.packageNames)
        return mapOf(
            "usageAccess" to access,
            "apps" to picks.mapNotNull { p -> appEntry(p.packageName)?.plus(mapOf("minutes" to p.minutes, "selected" to p.selected)) },
        )
    }

    private fun drawableToPng(drawable: Drawable): ByteArray {
        // The Flutter list displays these at 38dp; 48dp retains headroom while
        // reducing bitmap allocation, PNG encoding, and platform-channel IO.
        val size = (48 * activity.resources.displayMetrics.density).toInt().coerceAtLeast(48)
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(canvas)
        return ByteArrayOutputStream().use { output ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
            bitmap.recycle()
            output.toByteArray()
        }
    }

    private fun AppStateSnapshot.toMap(): Map<String, Any?> {
        return mapOf(
            "introAccepted" to introAccepted,
            "checkpointEnabled" to checkpointEnabled,
            "reviewCaptchaEnabled" to reviewCaptchaEnabled,
            "reviewFrequency" to reviewFrequency,
            "versionName" to versionName,
            "permissionSummary" to permissionSummary.toMap(),
            "pauseSummary" to pauseSummary.toMap(),
            "purposeCategories" to purposeCategories.map { it.toMap() },
            "purposeItems" to purposeItems.map { it.toMap() },
            "activityCategories" to activityCategories.map { it.toMap() },
            "questionBooks" to questionBooks.map { it.toMap() },
            "reviewQuestions" to reviewQuestions.map { it.toMap() },
            "questionPacks" to questionPacks.map { it.toMap() },
            "packBooks" to packBooks.map { it.toMap() },
            "packQuestions" to packQuestions.map { it.toMap() },
            "selectedQuestionBookIds" to selectedQuestionBookIds.toList(),
            "reviewQuestionCount" to reviewQuestionCount,
            "privacyConfiguration" to privacyConfiguration.toMap(),
            "journey" to mapOf("examName" to journey.examName, "examDate" to journey.examDate, "startedOn" to journey.startedOn, "goalKind" to repository.getGoalKind()),
            "returnedAt" to returnedAt,
            "studyChosenAt" to studyChosenAt,
            "studyLog" to studyLog.map { listOf(it.answeredAt, it.questionId, it.correct) },
        )
    }

    private fun PermissionSnapshot.toMap(): Map<String, Any?> = mapOf(
        "accessibilityEnabled" to accessibilityEnabled,
        "overlayEnabled" to overlayEnabled,
        "serviceRunning" to serviceRunning,
        "lastDetectedApp" to lastDetectedApp,
        "exclusionStatus" to exclusionStatus,
        "timerNotificationsEnabled" to timerNotificationsEnabled,
        "liveUpdateStatus" to liveUpdateStatus,
    )

    private fun PauseSnapshot.toMap(): Map<String, Any?> = mapOf(
        "mode" to mode.name,
        "untilElapsedRealtime" to untilElapsedRealtime,
        "description" to description,
    )

    private fun PrivacyConfiguration.toMap(): Map<String, Any?> = mapOf("summary" to summary)

    private fun PurposeCategoryModel.toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "name" to name,
        "displayOrder" to displayOrder,
        "isDefault" to isDefault,
    )

    private fun PurposeItemModel.toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "categoryId" to categoryId,
        "label" to label,
        "isDefault" to isDefault,
        "createdAt" to createdAt,
    )

    private fun ActivityCategoryModel.toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "name" to name,
        "displayOrder" to displayOrder,
        "isDefault" to isDefault,
    )

    private fun ReviewQuestionModel.toMap(): Map<String, Any?> = mapOf(
        "id" to id, "bookId" to bookId, "question" to question, "answer" to answer,
        "createdAt" to createdAt, "updatedAt" to updatedAt, "isEnabled" to isEnabled,
        "answerCount" to answerCount, "correctCount" to correctCount, "lastCorrect" to lastCorrect,
    )

    private fun QuestionBookModel.toMap(): Map<String, Any?> = mapOf("id" to id, "title" to title, "createdAt" to createdAt, "updatedAt" to updatedAt)
    private fun QuestionPackSummaryModel.toMap(): Map<String, Any?> = mapOf("id" to id, "title" to title, "exam" to exam, "questionCount" to questionCount, "createdAt" to createdAt, "answerCount" to answerCount, "correctCount" to correctCount)

    private fun Map<String, Any?>.toReviewQuestionModel(): ReviewQuestionModel = ReviewQuestionModel(
        id = this["id"]?.toString().orEmpty(),
        bookId = this["bookId"]?.toString().orEmpty(),
        question = this["question"]?.toString().orEmpty(),
        answer = this["answer"]?.toString().orEmpty(),
        createdAt = (this["createdAt"] as? Number)?.toLong() ?: System.currentTimeMillis(),
        updatedAt = (this["updatedAt"] as? Number)?.toLong() ?: System.currentTimeMillis(),
        isEnabled = this["isEnabled"] as? Boolean ?: true,
        answerCount = (this["answerCount"] as? Number)?.toInt() ?: 0,
        correctCount = (this["correctCount"] as? Number)?.toInt() ?: 0,
        lastCorrect = this["lastCorrect"] as? Boolean,
    )

    private fun MonthlyDashboard.toMap(): Map<String, Any?> = mapOf(
        "year" to year,
        "month" to month,
        "totalUsageSeconds" to totalUsageSeconds,
        "launchCount" to launchCount,
        "previousUsageSeconds" to previousUsageSeconds,
        "previousLaunchCount" to previousLaunchCount,
        "daily" to daily.map { mapOf("day" to it.day, "usageSeconds" to it.usageSeconds, "launchCount" to it.launchCount, "purposeCount" to it.purposeCount, "extensionCount" to it.extensionCount) },
        "topByUsage" to topByUsage.map { it.toMap() },
        "topByLaunches" to topByLaunches.map { it.toMap() },
        "purposeCategories" to purposeCategories.map { it.toMap() },
        "purposes" to purposes.map { it.toMap() },
        "noPurposeCount" to noPurposeCount,
        "previousNoPurposeCount" to previousNoPurposeCount,
        "noPurposeApps" to noPurposeApps.map { it.toMap() },
        "activityCategories" to activityCategories.map { it.toMap() },
        "activityApps" to activityApps.mapValues { (_, apps) -> apps.map { it.toMap() } },
        "recent" to recent.map {
            mapOf(
                "id" to it.id,
                "startedAt" to it.startedAt,
                "packageName" to it.packageName,
                "applicationLabel" to it.applicationLabel,
                "purposeText" to it.purposeText,
                "actualUsageSeconds" to it.actualUsageSeconds,
            )
        },
        "earliestMonth" to earliestMonth,
    )

    private fun TodayDashboard.toMap(): Map<String, Any?> = mapOf(
        "launchCount" to launchCount,
        "purposeCount" to purposeCount,
        "noPurposeCount" to noPurposeCount,
        "topPurposes" to topPurposes.map { it.toMap() },
        "recent" to recent.map {
            mapOf(
                "id" to it.id,
                "startedAt" to it.startedAt,
                "packageName" to it.packageName,
                "applicationLabel" to it.applicationLabel,
                "purposeText" to it.purposeText,
                "actualUsageSeconds" to it.actualUsageSeconds,
            )
        },
    )

    private fun AppUsage.toMap(): Map<String, Any?> = mapOf(
        "packageName" to packageName,
        "applicationLabel" to applicationLabel,
        "usageSeconds" to usageSeconds,
        "launchCount" to launchCount,
    )

    private fun Breakdown.toMap(): Map<String, Any?> = mapOf(
        "id" to id,
        "label" to label,
        "usageSeconds" to usageSeconds,
        "launchCount" to launchCount,
    )

    private fun Map<String, Any?>.toPurposeItemModel(): PurposeItemModel {
        return PurposeItemModel(
            id = (this["id"] as? String).orEmpty(),
            categoryId = (this["categoryId"] as? String).orEmpty(),
            label = (this["label"] as? String).orEmpty(),
            isDefault = (this["isDefault"] as? Boolean) ?: false,
            createdAt = (this["createdAt"] as? Number)?.toLong() ?: 0L,
        )
    }

    private fun Map<String, Any?>.toActivityCategoryModel(): ActivityCategoryModel {
        return ActivityCategoryModel(
            id = (this["id"] as? String).orEmpty(),
            name = (this["name"] as? String).orEmpty(),
            displayOrder = (this["displayOrder"] as? Number)?.toInt() ?: 0,
            isDefault = (this["isDefault"] as? Boolean) ?: false,
        )
    }

    private companion object { const val NOTIFICATION_PERMISSION_REQUEST = 7401 }
}
