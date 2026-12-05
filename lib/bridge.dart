import 'package:flutter/services.dart';

class AppSnapshot {
  AppSnapshot({
    required this.introAccepted,
    this.checkpointEnabled = true,
    this.reviewCaptchaEnabled = true,
    this.reviewFrequency = ReviewFrequency.every30Min,
    this.versionName = '1.0.0',
    this.activeSession,
    required this.permissionSummary,
    required this.pauseSummary,
    required this.purposeCategories,
    required this.purposeItems,
    required this.activityCategories,
    required this.privacyConfiguration,
    this.targetApps = const [],
    this.suggestedApps = const [],
    this.reviewQuestions = const [],
    this.questionBooks = const [],
    this.selectedQuestionBookIds = const {},
    this.reviewQuestionCount = 1,
    this.journey = const JourneyGoal(),
    this.studyLog = const [],
    this.returnedAt = const [],
    this.studyChosenAt = const [],
    this.questionPacks = const [],
    this.packBooks = const [],
    this.packQuestions = const [],
  });

  factory AppSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return AppSnapshot(
      introAccepted: map['introAccepted'] as bool? ?? false,
      checkpointEnabled: map['checkpointEnabled'] as bool? ?? true,
      reviewCaptchaEnabled: map['reviewCaptchaEnabled'] as bool? ?? true,
      reviewFrequency: ReviewFrequency.parse(map['reviewFrequency'] as String?),
      versionName: map['versionName'] as String? ?? '1.0.0',
      activeSession: map['activeSession'] is Map ? ActiveSessionSummary.fromMap(map['activeSession'] as Map<dynamic,dynamic>) : null,
      permissionSummary: PermissionSummary.fromMap(
        map['permissionSummary'] as Map<dynamic, dynamic>? ?? const {},
      ),
      pauseSummary: FeaturePauseSummary.fromMap(
        map['pauseSummary'] as Map<dynamic, dynamic>? ?? const {},
      ),
      purposeCategories:
          (map['purposeCategories'] as List<dynamic>? ?? const [])
              .map(
                (entry) =>
                    PurposeCategory.fromMap(entry as Map<dynamic, dynamic>),
              )
              .toList(),
      purposeItems:
          (map['purposeItems'] as List<dynamic>? ?? const [])
              .map(
                (entry) => PurposeItem.fromMap(entry as Map<dynamic, dynamic>),
              )
              .toList(),
      activityCategories:
          (map['activityCategories'] as List<dynamic>? ?? const [])
              .map(
                (entry) =>
                    ActivityCategory.fromMap(entry as Map<dynamic, dynamic>),
              )
              .toList(),
      privacyConfiguration: PrivacyConfiguration.fromMap(
        map['privacyConfiguration'] as Map<dynamic, dynamic>? ?? const {},
      ),
      targetApps:
          (map['targetApps'] as List<dynamic>? ?? const [])
              .map(
                (entry) => TargetApp.fromMap(entry as Map<dynamic, dynamic>),
              )
              .toList(),
      suggestedApps:
          (map['suggestedApps'] as List<dynamic>? ?? const [])
              .map((entry) => SuggestedApp.fromMap(entry as Map<dynamic, dynamic>))
              .toList(),
      reviewQuestions:
          (map['reviewQuestions'] as List<dynamic>? ?? const [])
              .map(
                (entry) =>
                    ReviewQuestion.fromMap(entry as Map<dynamic, dynamic>),
              )
              .toList(),
      questionBooks: (map['questionBooks'] as List<dynamic>? ?? const []).map((e) => QuestionBook.fromMap(e as Map<dynamic, dynamic>)).toList(),
      selectedQuestionBookIds: (map['selectedQuestionBookIds'] as List<dynamic>? ?? const []).map((e) => e.toString()).toSet(),
      reviewQuestionCount: (map['reviewQuestionCount'] as num?)?.toInt() ?? 1,
      journey: JourneyGoal.fromMap(map['journey'] as Map<dynamic, dynamic>? ?? const {}),
      studyLog: (map['studyLog'] as List<dynamic>? ?? const [])
          .whereType<List<dynamic>>()
          .where((e) => e.length >= 3)
          .map(StudyAnswer.fromList)
          .toList(),
      returnedAt: (map['returnedAt'] as List<dynamic>? ?? const []).whereType<num>().map((e) => e.toInt()).toList(),
      studyChosenAt: (map['studyChosenAt'] as List<dynamic>? ?? const []).whereType<num>().map((e) => e.toInt()).toList(),
      questionPacks: (map['questionPacks'] as List<dynamic>? ?? const []).map((e) => QuestionPackSummary.fromMap(e as Map<dynamic, dynamic>)).toList(),
      packBooks: (map['packBooks'] as List<dynamic>? ?? const []).map((e) => QuestionBook.fromMap(e as Map<dynamic, dynamic>)).toList(),
      packQuestions: (map['packQuestions'] as List<dynamic>? ?? const []).map((e) => ReviewQuestion.fromMap(e as Map<dynamic, dynamic>)).toList(),
    );
  }

  final bool introAccepted;
  final bool checkpointEnabled;
  final bool reviewCaptchaEnabled;
  final ReviewFrequency reviewFrequency;
  final String versionName;
  final ActiveSessionSummary? activeSession;
  final PermissionSummary permissionSummary;
  final FeaturePauseSummary pauseSummary;
  final List<PurposeCategory> purposeCategories;
  final List<PurposeItem> purposeItems;
  final List<ActivityCategory> activityCategories;
  final PrivacyConfiguration privacyConfiguration;
  final List<TargetApp> targetApps;

  /// よく開いているアプリの提案（D-057）。直近7日の回数と分。
  final List<SuggestedApp> suggestedApps;
  final List<ReviewQuestion> reviewQuestions;
  final List<QuestionBook> questionBooks;
  final Set<String> selectedQuestionBookIds;
  final int reviewQuestionCount;
  final JourneyGoal journey;
  final List<StudyAnswer> studyLog;

  /// 時間切れで［達成した］［脱線した］を選んだ時刻（ms）。記録を始めた 2026-11-15 以降の分だけ。
  final List<int> returnedAt;

  /// 開く前の1問のあと［勉強を続ける］を選んだ時刻（D-053、2026-11-20 から記録）。
  final List<int> studyChosenAt;

  /// 取り込んだ問題集（JSON v2）の一覧。本体の JSON は [NanishiniBridge.getQuestionPackJson] で読む。
  final List<QuestionPackSummary> questionPacks;

  /// 取り込んだ問題集を冊子・問題の形にしたもの（旅の道、D-048）。旧形式の管理画面には出さない。
  final List<QuestionBook> packBooks;
  final List<ReviewQuestion> packQuestions;

  /// 旅の道・出題・使用する冊子の選択で使う、旧形式と取り込んだ問題集を合わせた一覧。
  List<QuestionBook> get journeyBooks => [...questionBooks, ...packBooks];
  List<ReviewQuestion> get journeyQuestions => [...reviewQuestions, ...packQuestions];

  String categoryNameById(String id) {
    return purposeCategories
            .where((category) => category.id == id)
            .map((category) => category.name)
            .firstOrNull ??
        '未設定';
  }
}

/// 開く前の1問の頻度（D-021）。Kotlin の ReviewFrequency と同じ名前で受け渡す。
enum ReviewFrequency {
  every('EVERY', '毎回'),
  every30Min('EVERY_30_MIN', '30分に1回まで'),
  never('NEVER', '出さない');

  const ReviewFrequency(this.wire, this.label);
  final String wire, label;
  static ReviewFrequency parse(String? v) =>
      values.where((f) => f.wire == v).firstOrNull ?? ReviewFrequency.every30Min;
}

/// めざす検定と試験日（任意）。UI設計 v0.2 §2。
class JourneyGoal {
  const JourneyGoal({this.examName = '', this.examDate = '', this.startedOn = '', this.goalKind = ''});
  factory JourneyGoal.fromMap(Map<dynamic, dynamic> map) => JourneyGoal(
    examName: map['examName'] as String? ?? '',
    examDate: map['examDate'] as String? ?? '',
    startedOn: map['startedOn'] as String? ?? '',
    goalKind: map['goalKind'] as String? ?? '',
  );

  /// 伸ばしたいこと（D-058）：exam・school・language・brain。未選択は空。
  final String goalKind;

  /// 試験を決めた日（yyyy-MM-dd、Kotlin が保存する）。ホームの道のふもと（D-052）。
  final String startedOn;
  DateTime? get startDay => DateTime.tryParse(startedOn);
  final String examName;

  /// yyyy-MM-dd。未入力は空文字。
  final String examDate;
  bool get hasExam => examName.trim().isNotEmpty;
  DateTime? get examDay => DateTime.tryParse(examDate);
}

/// 1回の回答（問題ID・正誤・時刻だけ。画面の文章は含めない）。
class StudyAnswer {
  const StudyAnswer(this.answeredAt, this.questionId, this.correct);
  factory StudyAnswer.fromList(List<dynamic> v) => StudyAnswer(
    (v[0] as num).toInt(),
    v[1].toString(),
    v[2] == true,
  );
  final int answeredAt;
  final String questionId;
  final bool correct;
}

class ActiveSessionSummary {
  const ActiveSessionSummary(this.applicationLabel, this.purposeText, this.remainingMillis, [this.returnPoint = '']);
  factory ActiveSessionSummary.fromMap(Map<dynamic, dynamic> map) => ActiveSessionSummary(
    map['applicationLabel'] as String? ?? '',
    map['purposeText'] as String? ?? '',
    (map['remainingMillis'] as num?)?.toInt() ?? 0,
    map['returnPoint'] as String? ?? '',
  );
  final String applicationLabel, purposeText;
  final int remainingMillis;

  /// 開く時に本人が置いたチェックポイント（戻る場所）。検定とは限らない。
  final String returnPoint;
}

class TargetApp {
  const TargetApp({
    required this.packageName,
    required this.label,
    required this.enabled,
    this.iconBytes,
  });

  factory TargetApp.fromMap(Map<dynamic, dynamic> map) => TargetApp(
    packageName: map['packageName'] as String? ?? '',
    label: map['label'] as String? ?? '',
    enabled: map['enabled'] as bool? ?? true,
    iconBytes: map['icon'] as Uint8List?,
  );

  final String packageName;
  final String label;
  final bool enabled;
  final Uint8List? iconBytes;
}

class SuggestedApp {
  const SuggestedApp({required this.packageName, required this.label, required this.opens, required this.minutes, this.iconBytes});

  factory SuggestedApp.fromMap(Map<dynamic, dynamic> map) => SuggestedApp(
    packageName: map['packageName'] as String? ?? '',
    label: map['label'] as String? ?? '',
    opens: (map['opens'] as num?)?.toInt() ?? 0,
    minutes: (map['minutes'] as num?)?.toInt() ?? 0,
    iconBytes: map['icon'] as Uint8List?,
  );

  final String packageName;
  final String label;
  final int opens;
  final int minutes;
  final Uint8List? iconBytes;
}

/// はじめの画面の守るアプリの候補（D-058）。minutes は直近7日の分（使用状況を読めない時は null）。
class StartApp {
  const StartApp({required this.packageName, required this.label, this.minutes, this.selected = true, this.iconBytes});
  factory StartApp.fromMap(Map<dynamic, dynamic> map) => StartApp(
    packageName: map['packageName'] as String? ?? '',
    label: map['label'] as String? ?? '',
    minutes: (map['minutes'] as num?)?.toInt(),
    selected: map['selected'] as bool? ?? true,
    iconBytes: map['icon'] as Uint8List?,
  );
  final String packageName;
  final String label;
  final int? minutes;
  final bool selected;
  final Uint8List? iconBytes;
}

class StartApps {
  const StartApps({required this.usageAccess, required this.apps});
  factory StartApps.fromMap(Map<dynamic, dynamic> map) => StartApps(
    usageAccess: map['usageAccess'] as bool? ?? false,
    apps: (map['apps'] as List<dynamic>? ?? const []).map((e) => StartApp.fromMap(e as Map<dynamic, dynamic>)).toList(),
  );
  final bool usageAccess;
  final List<StartApp> apps;
}

class PermissionSummary {
  const PermissionSummary({
    required this.accessibilityEnabled,
    required this.overlayEnabled,
    required this.serviceRunning,
    required this.lastDetectedApp,
    required this.exclusionStatus,
    this.timerNotificationsEnabled = false,
    this.liveUpdateStatus = 'UNAVAILABLE',
  });

  factory PermissionSummary.fromMap(Map<dynamic, dynamic> map) {
    return PermissionSummary(
      accessibilityEnabled: map['accessibilityEnabled'] as bool? ?? false,
      overlayEnabled: map['overlayEnabled'] as bool? ?? false,
      serviceRunning: map['serviceRunning'] as bool? ?? false,
      lastDetectedApp: map['lastDetectedApp'] as String? ?? '',
      exclusionStatus: map['exclusionStatus'] as String? ?? '未確認',
      timerNotificationsEnabled:
          map['timerNotificationsEnabled'] as bool? ?? false,
      liveUpdateStatus: map['liveUpdateStatus'] as String? ?? 'UNAVAILABLE',
    );
  }

  final bool accessibilityEnabled;
  final bool overlayEnabled;
  final bool serviceRunning;
  final String lastDetectedApp;
  final String exclusionStatus;
  final bool timerNotificationsEnabled;
  final String liveUpdateStatus;
}

class FeaturePauseSummary {
  const FeaturePauseSummary({
    required this.description,
    this.mode = 'NONE',
    this.untilElapsedRealtime,
  });

  factory FeaturePauseSummary.fromMap(Map<dynamic, dynamic> map) {
    return FeaturePauseSummary(
      description: map['description'] as String? ?? '一時停止はありません。',
      mode: map['mode'] as String? ?? 'NONE',
      untilElapsedRealtime: (map['untilElapsedRealtime'] as num?)?.toInt(),
    );
  }

  final String description;
  final String mode;
  final int? untilElapsedRealtime;
  bool get isPaused => mode != 'NONE';
}

class PrivacyConfiguration {
  const PrivacyConfiguration({required this.summary});

  factory PrivacyConfiguration.fromMap(Map<dynamic, dynamic> map) {
    return PrivacyConfiguration(
      summary: map['summary'] as String? ?? 'プライバシー設定を読み込めませんでした。',
    );
  }

  final String summary;
}

class TodayDashboard {
  const TodayDashboard({
    required this.launchCount,
    required this.purposeCount,
    required this.noPurposeCount,
    required this.topPurposes,
    required this.recent,
  });

  factory TodayDashboard.fromMap(Map<dynamic, dynamic> map) => TodayDashboard(
    launchCount: (map['launchCount'] as num?)?.toInt() ?? 0,
    purposeCount: (map['purposeCount'] as num?)?.toInt() ?? 0,
    noPurposeCount: (map['noPurposeCount'] as num?)?.toInt() ?? 0,
    topPurposes:
        (map['topPurposes'] as List<dynamic>? ?? const [])
            .map(
              (item) => UsageBreakdown.fromMap(item as Map<dynamic, dynamic>),
            )
            .toList(),
    recent:
        (map['recent'] as List<dynamic>? ?? const [])
            .map((item) => RecentUsage.fromMap(item as Map<dynamic, dynamic>))
            .toList(),
  );

  final int launchCount;
  final int purposeCount;
  final int noPurposeCount;
  final List<UsageBreakdown> topPurposes;
  final List<RecentUsage> recent;

  int get purposeRate =>
      launchCount == 0 ? 0 : (purposeCount * 100 / launchCount).round();
}

class MonthlyDashboard {
  const MonthlyDashboard({
    required this.year,
    required this.month,
    required this.totalUsageSeconds,
    required this.launchCount,
    required this.previousUsageSeconds,
    required this.previousLaunchCount,
    required this.daily,
    required this.topByUsage,
    required this.topByLaunches,
    required this.purposeCategories,
    required this.purposes,
    required this.noPurposeCount,
    required this.previousNoPurposeCount,
    required this.noPurposeApps,
    required this.activityCategories,
    required this.activityApps,
    required this.recent,
    required this.earliestMonth,
  });

  factory MonthlyDashboard.fromMap(Map<dynamic, dynamic> map) {
    List<T> list<T>(String key, T Function(Map<dynamic, dynamic>) parse) =>
        (map[key] as List<dynamic>? ?? const [])
            .map((value) => parse(value as Map<dynamic, dynamic>))
            .toList();
    final activityMap =
        map['activityApps'] as Map<dynamic, dynamic>? ?? const {};
    return MonthlyDashboard(
      year: (map['year'] as num?)?.toInt() ?? DateTime.now().year,
      month: (map['month'] as num?)?.toInt() ?? DateTime.now().month,
      totalUsageSeconds: (map['totalUsageSeconds'] as num?)?.toInt() ?? 0,
      launchCount: (map['launchCount'] as num?)?.toInt() ?? 0,
      previousUsageSeconds: (map['previousUsageSeconds'] as num?)?.toInt() ?? 0,
      previousLaunchCount: (map['previousLaunchCount'] as num?)?.toInt() ?? 0,
      daily: list('daily', DailyUsage.fromMap),
      topByUsage: list('topByUsage', AppUsage.fromMap),
      topByLaunches: list('topByLaunches', AppUsage.fromMap),
      purposeCategories: list('purposeCategories', UsageBreakdown.fromMap),
      purposes: list('purposes', UsageBreakdown.fromMap),
      noPurposeCount: (map['noPurposeCount'] as num?)?.toInt() ?? 0,
      previousNoPurposeCount:
          (map['previousNoPurposeCount'] as num?)?.toInt() ?? 0,
      noPurposeApps: list('noPurposeApps', AppUsage.fromMap),
      activityCategories: list('activityCategories', UsageBreakdown.fromMap),
      activityApps: activityMap.map(
        (key, value) => MapEntry(
          key.toString(),
          (value as List<dynamic>)
              .map((item) => AppUsage.fromMap(item as Map<dynamic, dynamic>))
              .toList(),
        ),
      ),
      recent: list('recent', RecentUsage.fromMap),
      earliestMonth: map['earliestMonth'] as String?,
    );
  }

  final int year;
  final int month;
  final int totalUsageSeconds;
  final int launchCount;
  final int previousUsageSeconds;
  final int previousLaunchCount;
  final List<DailyUsage> daily;
  final List<AppUsage> topByUsage;
  final List<AppUsage> topByLaunches;
  final List<UsageBreakdown> purposeCategories;
  final List<UsageBreakdown> purposes;
  final int noPurposeCount;
  final int previousNoPurposeCount;
  final List<AppUsage> noPurposeApps;
  final List<UsageBreakdown> activityCategories;
  final Map<String, List<AppUsage>> activityApps;
  final List<RecentUsage> recent;
  final String? earliestMonth;
}

class DailyUsage {
  const DailyUsage(this.day, this.usageSeconds, this.launchCount, [this.purposeCount = 0, this.extensionCount = 0]);
  factory DailyUsage.fromMap(Map<dynamic, dynamic> map) => DailyUsage(
    (map['day'] as num?)?.toInt() ?? 0,
    (map['usageSeconds'] as num?)?.toInt() ?? 0,
    (map['launchCount'] as num?)?.toInt() ?? 0,
    (map['purposeCount'] as num?)?.toInt() ?? 0,
    (map['extensionCount'] as num?)?.toInt() ?? 0,
  );
  final int day;
  final int usageSeconds;
  final int launchCount;
  final int purposeCount;

  /// その日に始めた利用で延長した回数
  final int extensionCount;
}

class AppUsage {
  const AppUsage(
    this.packageName,
    this.applicationLabel,
    this.usageSeconds,
    this.launchCount,
  );
  factory AppUsage.fromMap(Map<dynamic, dynamic> map) => AppUsage(
    map['packageName'] as String? ?? '',
    map['applicationLabel'] as String? ?? '',
    (map['usageSeconds'] as num?)?.toInt() ?? 0,
    (map['launchCount'] as num?)?.toInt() ?? 0,
  );
  final String packageName;
  final String applicationLabel;
  final int usageSeconds;
  final int launchCount;
}

class UsageBreakdown {
  const UsageBreakdown(
    this.id,
    this.label,
    this.usageSeconds,
    this.launchCount,
  );
  factory UsageBreakdown.fromMap(Map<dynamic, dynamic> map) => UsageBreakdown(
    map['id'] as String? ?? '',
    map['label'] as String? ?? '未設定',
    (map['usageSeconds'] as num?)?.toInt() ?? 0,
    (map['launchCount'] as num?)?.toInt() ?? 0,
  );
  final String id;
  final String label;
  final int usageSeconds;
  final int launchCount;
}

class RecentUsage {
  const RecentUsage(
    this.id,
    this.startedAt,
    this.packageName,
    this.applicationLabel,
    this.purposeText,
    this.actualUsageSeconds,
  );
  factory RecentUsage.fromMap(Map<dynamic, dynamic> map) => RecentUsage(
    map['id'] as String? ?? '',
    (map['startedAt'] as num?)?.toInt() ?? 0,
    map['packageName'] as String? ?? '',
    map['applicationLabel'] as String? ?? '',
    map['purposeText'] as String? ?? '',
    (map['actualUsageSeconds'] as num?)?.toInt() ?? 0,
  );
  final String id;
  final int startedAt;
  final String packageName;
  final String applicationLabel;
  final String purposeText;
  final int actualUsageSeconds;
}

class PurposeCategory {
  const PurposeCategory({
    required this.id,
    required this.name,
    required this.displayOrder,
    required this.isDefault,
  });

  factory PurposeCategory.fromMap(Map<dynamic, dynamic> map) {
    return PurposeCategory(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      displayOrder: map['displayOrder'] as int? ?? 0,
      isDefault: map['isDefault'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final int displayOrder;
  final bool isDefault;
}

class PurposeItem {
  const PurposeItem({
    required this.id,
    required this.categoryId,
    required this.label,
    required this.isDefault,
    required this.createdAt,
  });

  factory PurposeItem.fromMap(Map<dynamic, dynamic> map) {
    return PurposeItem(
      id: map['id'] as String? ?? '',
      categoryId: map['categoryId'] as String? ?? '',
      label: map['label'] as String? ?? '',
      isDefault: map['isDefault'] as bool? ?? false,
      createdAt: map['createdAt'] as int? ?? 0,
    );
  }

  final String id;
  final String categoryId;
  final String label;
  final bool isDefault;
  final int createdAt;

  PurposeItem copyWith({
    String? id,
    String? categoryId,
    String? label,
    bool? isDefault,
    int? createdAt,
  }) {
    return PurposeItem(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      label: label ?? this.label,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class ActivityCategory {
  const ActivityCategory({
    required this.id,
    required this.name,
    required this.displayOrder,
    required this.isDefault,
  });

  factory ActivityCategory.fromMap(Map<dynamic, dynamic> map) {
    return ActivityCategory(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      displayOrder: map['displayOrder'] as int? ?? 0,
      isDefault: map['isDefault'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final int displayOrder;
  final bool isDefault;

  ActivityCategory copyWith({
    String? id,
    String? name,
    int? displayOrder,
    bool? isDefault,
  }) {
    return ActivityCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      displayOrder: displayOrder ?? this.displayOrder,
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

class PurposeItemDraft {
  const PurposeItemDraft({required this.label, required this.categoryId});

  final String label;
  final String categoryId;
}

class ActivityCategoryDraft {
  const ActivityCategoryDraft({required this.name});

  final String name;
}

class ReviewQuestion {
  const ReviewQuestion({
    required this.id,
    required this.bookId,
    required this.question,
    required this.answer,
    required this.createdAt,
    this.updatedAt = 0,
    this.isEnabled = true,
    this.answerCount = 0,
    this.correctCount = 0,
    this.lastCorrect,
  });

  factory ReviewQuestion.fromMap(Map<dynamic, dynamic> map) => ReviewQuestion(
    id: map['id'] as String? ?? '',
    bookId: map['bookId'] as String? ?? '',
    question: map['question'] as String? ?? '',
    answer: map['answer'] as String? ?? '',
    createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    isEnabled: map['isEnabled'] as bool? ?? true,
    answerCount: (map['answerCount'] as num?)?.toInt() ?? 0,
    correctCount: (map['correctCount'] as num?)?.toInt() ?? 0,
    lastCorrect: map['lastCorrect'] as bool?,
  );

  final String id;
  final String bookId;
  final String question;
  final String answer;
  final int createdAt;
  final int updatedAt;
  final bool isEnabled;
  final int answerCount, correctCount;

  /// 直近の回答が正解か。null は未回答。
  final bool? lastCorrect;

  /// 取り組んだ＝一度でも答え合わせを見た。理解できた＝直近の回答が正解（§2 の仮の定義）。
  /// 取り組んだ：答えたことがある。取り込んだ問題集は回数を持たないので直近の結果でも判定する（D-048）。
  bool get attempted => answerCount > 0 || lastCorrect != null;
  bool get understood => lastCorrect == true;
  double get accuracy => answerCount == 0 ? 0 : correctCount * 100 / answerCount;

  Map<String, Object?> toMap() => {
    'id': id,
    'bookId': bookId,
    'question': question,
    'answer': answer,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'isEnabled': isEnabled,
    'answerCount': answerCount,
    'correctCount': correctCount,
    'lastCorrect': lastCorrect,
  };

  ReviewQuestion copyWith({
    String? question,
    String? answer,
    bool? isEnabled,
  }) => ReviewQuestion(
    id: id,
    bookId: bookId,
    question: question ?? this.question,
    answer: answer ?? this.answer,
    createdAt: createdAt,
    updatedAt: updatedAt,
    isEnabled: isEnabled ?? this.isEnabled,
    answerCount: answerCount,
    correctCount: correctCount,
    lastCorrect: lastCorrect,
  );
}

class QuestionBook {
  const QuestionBook({required this.id, required this.title, required this.createdAt, required this.updatedAt});
  factory QuestionBook.fromMap(Map<dynamic, dynamic> map) => QuestionBook(id: map['id'] as String? ?? '', title: map['title'] as String? ?? '', createdAt: (map['createdAt'] as num?)?.toInt() ?? 0, updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0);
  final String id, title;
  final int createdAt, updatedAt;
}

abstract class NanishiniBridge {
  const NanishiniBridge();

  Future<AppSnapshot> loadSnapshot();
  Future<void> acceptIntro();
  Future<void> openAccessibilitySettings();
  Future<void> openOverlaySettings();
  Future<void> requestNotificationPermission();
  Future<void> openNotificationSettings();
  Future<void> pauseForMinutes(int minutes);
  Future<void> pauseUntilNextAppOpen();
  Future<void> resumeFeature();
  Future<void> setEnabledTargetPackages(Set<String> packageNames);
  Future<void> runOverlayTest();
  Future<void> addPurposeItem(PurposeItemDraft draft);
  Future<void> updatePurposeItem(PurposeItem item);
  Future<void> deletePurposeItem(String id);
  Future<void> addActivityCategory(ActivityCategoryDraft draft);
  Future<void> updateActivityCategory(ActivityCategory item);
  Future<void> deleteActivityCategory(String id);
  Future<void> addReviewQuestion(String bookId, String question, String answer) =>
      throw UnimplementedError();
  Future<int> addReviewQuestions(String bookId, List<ReviewQuestion> questions) =>
      throw UnimplementedError();
  Future<void> updateReviewQuestion(ReviewQuestion question) =>
      throw UnimplementedError();
  Future<void> deleteReviewQuestion(String id) => throw UnimplementedError();
  Future<void> addQuestionBook(String title) => throw UnimplementedError();
  Future<void> updateQuestionBook(String id, String title) => throw UnimplementedError();
  Future<void> deleteQuestionBook(String id) => throw UnimplementedError();
  Future<void> setSelectedQuestionBookIds(Set<String> ids) => throw UnimplementedError();
  Future<void> setReviewQuestionCount(int count) => throw UnimplementedError();
  Future<void> setCheckpointEnabled(bool enabled) => throw UnimplementedError();
  Future<void> setReviewCaptchaEnabled(bool enabled) => throw UnimplementedError();
  Future<void> recordReviewAnswer(String id, bool correct) => throw UnimplementedError();
  Future<void> setJourneyGoal(JourneyGoal goal) => throw UnimplementedError();
  Future<StartApps> loadStartApps() async => const StartApps(usageAccess: false, apps: []);
  Future<void> openUsageAccessSettings() async {}
  /// 文字を Android の共有画面で他のアプリへ渡す（D-059）。開けなければ false。
  Future<bool> shareText(String text) async => false;
  Future<void> setGoalKind(String kind) async {}

  /// 問題集ファイルを選ぶ（TASK-005）。やめた時は null。上限を超えたら PlatformException(too_large)。
  Future<PickedPackFile?> pickQuestionPackFile(int maxBytes) => throw UnimplementedError();

  /// 検査済みの問題集を保存し、出題対象にする。戻り値は問題集の ID。
  Future<String> addQuestionPack({required String title, required String exam, required int questionCount, required String json}) => throw UnimplementedError();
  Future<String> getQuestionPackJson(String id) => throw UnimplementedError();
  Future<void> deleteQuestionPack(String id) => throw UnimplementedError();
  Future<Map<String, QuestionStat>> getQuestionPackStats(String id) => throw UnimplementedError();
  /// 解答の結果を記録する。outcome は correct／partial／incorrect。旅の道にも数える（正解だけが理解できた）。
  Future<void> recordQuestionPackResults(String packId, Map<String, String> outcomes) => throw UnimplementedError();
  Future<void> setReviewFrequency(ReviewFrequency frequency) => throw UnimplementedError();
  Future<MonthlyDashboard> loadMonthlyDashboard(int year, int month);
  Future<TodayDashboard> loadTodayDashboard() async {
    final now = DateTime.now();
    final month = await loadMonthlyDashboard(now.year, now.month);
    final today = month.daily.where((item) => item.day == now.day).firstOrNull;
    return TodayDashboard(
      launchCount: today?.launchCount ?? 0,
      purposeCount: 0,
      noPurposeCount: 0,
      topPurposes: const [],
      recent: month.recent.take(3).toList(),
    );
  }

  Future<void> deleteUsageHistory();
  Future<void> deleteAllData();
}

class MethodChannelNanishiniBridge extends NanishiniBridge {
  const MethodChannelNanishiniBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('nanishini/bridge');

  final MethodChannel _channel;

  @override
  Future<AppSnapshot> loadSnapshot() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getAppState',
    );
    if (result == null) {
      throw PlatformException(
        code: 'empty_state',
        message: 'ネイティブ状態を取得できませんでした',
      );
    }
    return AppSnapshot.fromMap(result);
  }

  @override
  Future<void> acceptIntro() => _channel.invokeMethod<void>('acceptIntro');

  @override
  Future<void> openAccessibilitySettings() =>
      _channel.invokeMethod<void>('openAccessibilitySettings');

  @override
  Future<void> openOverlaySettings() =>
      _channel.invokeMethod<void>('openOverlaySettings');

  @override
  Future<void> requestNotificationPermission() =>
      _channel.invokeMethod<void>('requestNotificationPermission');

  @override
  Future<void> openNotificationSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');

  @override
  Future<void> pauseForMinutes(int minutes) =>
      _channel.invokeMethod<void>('pauseForMinutes', {'minutes': minutes});

  @override
  Future<void> pauseUntilNextAppOpen() =>
      _channel.invokeMethod<void>('pauseUntilNextAppOpen');

  @override
  Future<void> resumeFeature() => _channel.invokeMethod<void>('resumeFeature');

  @override
  Future<void> setEnabledTargetPackages(Set<String> packageNames) =>
      _channel.invokeMethod<void>('setEnabledTargetPackages', {
        'packageNames': packageNames.toList(),
      });

  @override
  Future<void> runOverlayTest() =>
      _channel.invokeMethod<void>('runOverlayTest');

  @override
  Future<void> addPurposeItem(PurposeItemDraft draft) =>
      _channel.invokeMethod<void>('addPurposeItem', draft.toMap());

  @override
  Future<void> updatePurposeItem(PurposeItem item) =>
      _channel.invokeMethod<void>('updatePurposeItem', item.toMap());

  @override
  Future<void> deletePurposeItem(String id) =>
      _channel.invokeMethod<void>('deletePurposeItem', {'id': id});

  @override
  Future<void> addActivityCategory(ActivityCategoryDraft draft) =>
      _channel.invokeMethod<void>('addActivityCategory', draft.toMap());

  @override
  Future<void> updateActivityCategory(ActivityCategory item) =>
      _channel.invokeMethod<void>('updateActivityCategory', item.toMap());

  @override
  Future<void> deleteActivityCategory(String id) =>
      _channel.invokeMethod<void>('deleteActivityCategory', {'id': id});

  @override
  Future<void> addReviewQuestion(String bookId, String question, String answer) =>
      _channel.invokeMethod<void>('addReviewQuestion', {
        'bookId': bookId,
        'question': question,
        'answer': answer,
      });

  @override
  Future<int> addReviewQuestions(String bookId, List<ReviewQuestion> questions) async =>
      (await _channel.invokeMethod<int>('addReviewQuestions', {
        'bookId': bookId,
        'items':
            questions
                .map(
                  (item) => {'question': item.question, 'answer': item.answer},
                )
                .toList(),
      })) ??
      0;

  @override
  Future<void> updateReviewQuestion(ReviewQuestion question) =>
      _channel.invokeMethod<void>('updateReviewQuestion', question.toMap());

  @override
  Future<void> deleteReviewQuestion(String id) =>
      _channel.invokeMethod<void>('deleteReviewQuestion', {'id': id});

  @override Future<void> addQuestionBook(String title) => _channel.invokeMethod<void>('addQuestionBook', {'title': title});
  @override Future<void> updateQuestionBook(String id, String title) => _channel.invokeMethod<void>('updateQuestionBook', {'id': id, 'title': title});
  @override Future<void> deleteQuestionBook(String id) => _channel.invokeMethod<void>('deleteQuestionBook', {'id': id});
  @override Future<void> setSelectedQuestionBookIds(Set<String> ids) => _channel.invokeMethod<void>('setSelectedQuestionBookIds', {'ids': ids.toList()});
  @override Future<void> setReviewQuestionCount(int count) => _channel.invokeMethod<void>('setReviewQuestionCount', {'count': count});
  @override Future<void> setCheckpointEnabled(bool enabled) => _channel.invokeMethod<void>('setCheckpointEnabled', {'enabled': enabled});
  @override Future<void> setReviewCaptchaEnabled(bool enabled) => _channel.invokeMethod<void>('setReviewCaptchaEnabled', {'enabled': enabled});
  @override Future<void> recordReviewAnswer(String id, bool correct) => _channel.invokeMethod<void>('recordReviewAnswer', {'id': id, 'correct': correct});
  @override Future<void> setReviewFrequency(ReviewFrequency frequency) => _channel.invokeMethod<void>('setReviewFrequency', {'frequency': frequency.wire});
  @override
  Future<StartApps> loadStartApps() async =>
      StartApps.fromMap(await _channel.invokeMethod<Map<dynamic, dynamic>>('loadStartApps') ?? const {});
  @override Future<void> openUsageAccessSettings() => _channel.invokeMethod<void>('openUsageAccessSettings');
  @override Future<bool> shareText(String text) async => await _channel.invokeMethod<bool>('shareText', {'text': text}) ?? false;
  @override Future<void> setGoalKind(String kind) => _channel.invokeMethod<void>('setGoalKind', {'kind': kind});
  @override Future<void> setJourneyGoal(JourneyGoal goal) => _channel.invokeMethod<void>('setJourneyGoal', {'examName': goal.examName, 'examDate': goal.examDate});
  @override Future<PickedPackFile?> pickQuestionPackFile(int maxBytes) async {
    final m = await _channel.invokeMapMethod<String, dynamic>('pickQuestionPackFile', {'maxBytes': maxBytes});
    if (m == null) return null;
    return PickedPackFile(name: m['name'] as String?, bytes: m['bytes'] as Uint8List);
  }
  @override
  Future<String> addQuestionPack({required String title, required String exam, required int questionCount, required String json}) async {
    final id = await _channel.invokeMethod<String>('addQuestionPack', {'title': title, 'exam': exam, 'questionCount': questionCount, 'json': json});
    if (id == null || id.isEmpty) throw PlatformException(code: 'pack_save_failed', message: '問題集を保存できませんでした');
    return id;
  }
  @override
  Future<String> getQuestionPackJson(String id) async {
    final json = await _channel.invokeMethod<String>('getQuestionPackJson', {'id': id});
    if (json == null) throw PlatformException(code: 'pack_not_found', message: '問題集が見つかりません');
    return json;
  }
  @override Future<void> deleteQuestionPack(String id) => _channel.invokeMethod<void>('deleteQuestionPack', {'id': id});
  @override
  Future<Map<String, QuestionStat>> getQuestionPackStats(String id) async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('getQuestionPackStats', {'id': id}) ?? const {};
    return raw.map((k, v) => MapEntry(k, QuestionStat(((v as Map)['answerCount'] as num?)?.toInt() ?? 0, (v['correctCount'] as num?)?.toInt() ?? 0)));
  }
  @override Future<void> recordQuestionPackResults(String packId, Map<String, String> outcomes) => _channel.invokeMethod<void>('recordQuestionPackResults', {'packId': packId, 'outcomes': outcomes});

  @override
  Future<MonthlyDashboard> loadMonthlyDashboard(int year, int month) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getMonthlyDashboard',
      {'year': year, 'month': month},
    );
    if (result == null) {
      throw PlatformException(
        code: 'empty_dashboard',
        message: '分析データを取得できませんでした',
      );
    }
    return MonthlyDashboard.fromMap(result);
  }

  @override
  Future<TodayDashboard> loadTodayDashboard() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'getTodayDashboard',
    );
    if (result == null) {
      throw PlatformException(
        code: 'empty_today',
        message: '今日の利用状況を取得できませんでした',
      );
    }
    return TodayDashboard.fromMap(result);
  }

  @override
  Future<void> deleteUsageHistory() =>
      _channel.invokeMethod<void>('deleteUsageHistory');

  @override
  Future<void> deleteAllData() => _channel.invokeMethod<void>('deleteAllData');
}

extension on PurposeItemDraft {
  Map<String, dynamic> toMap() => {'label': label, 'categoryId': categoryId};
}

extension on ActivityCategoryDraft {
  Map<String, dynamic> toMap() => {'name': name};
}

extension on PurposeItem {
  Map<String, dynamic> toMap() => {
    'id': id,
    'categoryId': categoryId,
    'label': label,
    'isDefault': isDefault,
    'createdAt': createdAt,
  };
}

extension on ActivityCategory {
  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'displayOrder': displayOrder,
    'isDefault': isDefault,
  };
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class PickedPackFile {
  const PickedPackFile({required this.name, required this.bytes});
  final String? name;
  final Uint8List bytes;
}

/// Kotlin の PackJourney と同じ問題の ID（区切りは U+001F）。冊子の ID は問題集の ID のまま。
const _packSep = '\u001F';
String packQuestionId(String packId, String questionId) => 'pack$_packSep$packId$_packSep$questionId';
bool isPackId(String id) => id.startsWith('pack$_packSep');
(String, String)? parsePackQuestionId(String id) {
  if (!isPackId(id)) return null;
  final parts = id.split(_packSep);
  return parts.length == 3 ? (parts[1], parts[2]) : null;
}

/// 取り込んだ問題集（JSON v2）の一覧用の情報。
class QuestionPackSummary {
  const QuestionPackSummary({required this.id, required this.title, required this.exam, required this.questionCount, required this.createdAt, this.answerCount = 0, this.correctCount = 0});
  factory QuestionPackSummary.fromMap(Map<dynamic, dynamic> map) => QuestionPackSummary(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        exam: map['exam'] as String? ?? '',
        questionCount: (map['questionCount'] as num?)?.toInt() ?? 0,
        createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
        answerCount: (map['answerCount'] as num?)?.toInt() ?? 0,
        correctCount: (map['correctCount'] as num?)?.toInt() ?? 0,
      );
  final String id, title, exam;
  final int questionCount, createdAt, answerCount, correctCount;
}

/// 問題ごとの解答の記録。
class QuestionStat {
  const QuestionStat(this.answerCount, this.correctCount);
  final int answerCount, correctCount;
}
