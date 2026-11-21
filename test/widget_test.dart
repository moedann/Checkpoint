import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nanisini/bridge.dart';
import 'package:nanisini/main.dart';
import 'package:nanisini/screens/settings_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

class FakeBridge extends NanishiniBridge {
  FakeBridge({required this.snapshot});

  final savedTargets = <Set<String>>[];
  @override
  Future<void> setEnabledTargetPackages(Set<String> packageNames) async {
    savedTargets.add(packageNames);
  }

  AppSnapshot snapshot;
  int introAcceptedCount = 0;
  final recordedAnswers = <(String, bool)>[];
  final savedGoals = <JourneyGoal>[];

  @override
  Future<void> recordReviewAnswer(String id, bool correct) async {
    recordedAnswers.add((id, correct));
  }

  @override
  Future<void> setJourneyGoal(JourneyGoal goal) async {
    savedGoals.add(goal);
    snapshot = copySnapshot(snapshot, journey: goal);
  }

  final savedFrequencies = <ReviewFrequency>[];
  @override
  Future<void> setReviewFrequency(ReviewFrequency frequency) async {
    savedFrequencies.add(frequency);
  }

  @override
  Future<void> setSelectedQuestionBookIds(Set<String> ids) async {
    snapshot = copySnapshot(snapshot, selectedQuestionBookIds: ids);
  }

  @override
  Future<AppSnapshot> loadSnapshot() async => snapshot;

  @override
  Future<void> acceptIntro() async {
    introAcceptedCount += 1;
    snapshot = copySnapshot(snapshot, introAccepted: true);
  }

  @override
  Future<void> addActivityCategory(ActivityCategoryDraft draft) async {}

  @override
  Future<void> addPurposeItem(PurposeItemDraft draft) async {}

  @override
  Future<void> deleteActivityCategory(String id) async {}

  @override
  Future<void> deletePurposeItem(String id) async {}

  @override
  Future<void> deleteAllData() async {}

  @override
  Future<void> deleteUsageHistory() async {}

  @override
  Future<MonthlyDashboard> loadMonthlyDashboard(int year, int month) async =>
      MonthlyDashboard(
        year: year,
        month: month,
        totalUsageSeconds: 0,
        launchCount: 0,
        previousUsageSeconds: 0,
        previousLaunchCount: 0,
        daily: const [],
        topByUsage: const [],
        topByLaunches: const [],
        purposeCategories: const [],
        purposes: const [],
        noPurposeCount: 0,
        previousNoPurposeCount: 0,
        noPurposeApps: const [],
        activityCategories: const [],
        activityApps: const {},
        recent: const [],
        earliestMonth: null,
      );

  @override
  Future<void> openAccessibilitySettings() async {}

  @override
  Future<void> openOverlaySettings() async {}

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<void> openNotificationSettings() async {}

  final pausedMinutes = <int>[];
  @override
  Future<void> pauseForMinutes(int minutes) async {
    pausedMinutes.add(minutes);
  }

  @override
  Future<void> pauseUntilNextAppOpen() async {}

  @override
  Future<void> resumeFeature() async {}

  @override
  Future<void> runOverlayTest() async {}

  @override
  Future<void> updateActivityCategory(ActivityCategory item) async {}

  @override
  Future<void> updatePurposeItem(PurposeItem item) async {}
}

AppSnapshot copySnapshot(
  AppSnapshot s, {
  bool? introAccepted,
  JourneyGoal? journey,
  Set<String>? selectedQuestionBookIds,
  List<ReviewQuestion>? reviewQuestions,
  List<StudyAnswer>? studyLog,
  ActiveSessionSummary? activeSession,
}) => AppSnapshot(
  introAccepted: introAccepted ?? s.introAccepted,
  checkpointEnabled: s.checkpointEnabled,
  reviewCaptchaEnabled: s.reviewCaptchaEnabled,
  permissionSummary: s.permissionSummary,
  pauseSummary: s.pauseSummary,
  purposeCategories: s.purposeCategories,
  purposeItems: s.purposeItems,
  activityCategories: s.activityCategories,
  privacyConfiguration: s.privacyConfiguration,
  targetApps: s.targetApps,
  reviewQuestions: reviewQuestions ?? s.reviewQuestions,
  questionBooks: s.questionBooks,
  selectedQuestionBookIds: selectedQuestionBookIds ?? s.selectedQuestionBookIds,
  reviewQuestionCount: s.reviewQuestionCount,
  journey: journey ?? s.journey,
  studyLog: studyLog ?? s.studyLog,
  returnedAt: s.returnedAt,
  activeSession: activeSession ?? s.activeSession,
);

void main() {
  testWidgets('first launch explains the value before entering the app', (
    tester,
  ) async {
    final bridge = FakeBridge(
      snapshot: AppSnapshot(
        introAccepted: false,
        permissionSummary: const PermissionSummary(
          accessibilityEnabled: true,
          overlayEnabled: true,
          serviceRunning: false,
          lastDetectedApp: '',
          exclusionStatus: '未確認',
        ),
        pauseSummary: const FeaturePauseSummary(description: '一時停止はありません。'),
        purposeCategories: const [
          PurposeCategory(
            id: 'contact',
            name: '連絡',
            displayOrder: 1,
            isDefault: true,
          ),
        ],
        purposeItems: const [
          PurposeItem(
            id: 'purpose-1',
            categoryId: 'contact',
            label: 'メッセージを確認する',
            isDefault: true,
            createdAt: 0,
          ),
        ],
        activityCategories: const [
          ActivityCategory(
            id: 'activity-1',
            name: '仕事',
            displayOrder: 1,
            isDefault: true,
          ),
        ],
        privacyConfiguration: const PrivacyConfiguration(
          summary: '利用履歴は端末内に保存し、外部サーバーには送信しません。',
        ),
      ),
    );

    await tester.pumpWidget(NanishiniApp(bridge: bridge));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('何の合格を\nめざしますか？'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('accept_intro_button')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // めざす検定が空の間は先へ進めない
    expect(
      tester.widget<FilledButton>(find.byKey(const ValueKey('accept_intro_button'))).onPressed,
      isNull,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('exam_name_field')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(find.byKey(const ValueKey('exam_name_field')), '基本情報技術者試験');
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('accept_intro_button')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('accept_intro_button')));
    await tester.pumpAndSettle();
    expect(bridge.introAcceptedCount, 0);
    expect(bridge.savedGoals.single.examName, '基本情報技術者試験');
    bridge.snapshot = AppSnapshot(
      introAccepted: false,
      permissionSummary: const PermissionSummary(
        accessibilityEnabled: true,
        overlayEnabled: true,
        serviceRunning: true,
        lastDetectedApp: '',
        exclusionStatus: '成功',
        timerNotificationsEnabled: true,
      ),
      pauseSummary: bridge.snapshot.pauseSummary,
      purposeCategories: bridge.snapshot.purposeCategories,
      purposeItems: bridge.snapshot.purposeItems,
      activityCategories: bridge.snapshot.activityCategories,
      privacyConfiguration: bridge.snapshot.privacyConfiguration,
      journey: bridge.snapshot.journey,
    );
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('accept_intro_button')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('accept_intro_button')));
    await tester.pumpAndSettle();
    expect(bridge.introAcceptedCount, 1);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  test('snapshot resolves category names', () {
    final snapshot = AppSnapshot(
      introAccepted: true,
      permissionSummary: const PermissionSummary(
        accessibilityEnabled: true,
        overlayEnabled: true,
        serviceRunning: true,
        lastDetectedApp: 'Instagram',
        exclusionStatus: '成功',
      ),
      pauseSummary: const FeaturePauseSummary(description: '15分停止中'),
      purposeCategories: const [
        PurposeCategory(
          id: 'contact',
          name: '連絡',
          displayOrder: 1,
          isDefault: true,
        ),
      ],
      purposeItems: const [
        PurposeItem(
          id: 'purpose-1',
          categoryId: 'contact',
          label: 'メッセージを確認する',
          isDefault: true,
          createdAt: 0,
        ),
      ],
      activityCategories: const [
        ActivityCategory(
          id: 'activity-1',
          name: '仕事',
          displayOrder: 1,
          isDefault: true,
        ),
      ],
      privacyConfiguration: const PrivacyConfiguration(
        summary: '利用履歴は端末内に保存し、外部サーバーには送信しません。',
      ),
    );

    expect(snapshot.categoryNameById('contact'), '連絡');
    expect(snapshot.categoryNameById('missing'), '未設定');
  });

  testWidgets('four-tab shell renders home status and navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final bridge = FakeBridge(
      snapshot: AppSnapshot(
        introAccepted: true,
        permissionSummary: const PermissionSummary(
          accessibilityEnabled: false,
          overlayEnabled: false,
          serviceRunning: false,
          lastDetectedApp: '',
          exclusionStatus: '未確認',
        ),
        pauseSummary: const FeaturePauseSummary(description: '一時停止はありません。'),
        purposeCategories: const [],
        purposeItems: const [],
        activityCategories: const [],
        privacyConfiguration: const PrivacyConfiguration(
          summary: '利用履歴は端末内に保存します。',
        ),
      ),
    );

    await tester.pumpWidget(NanishiniApp(bridge: bridge));
    await tester.pumpAndSettle();

    expect(find.text('！ 設定が必要です'), findsOneWidget);
    expect(find.text('問題集がまだありません'), findsOneWidget);
    for (final tab in ['ホーム', '本棚', '記録', '設定']) {
      expect(find.text(tab), findsOneWidget);
    }
    await tester.tap(find.text('記録'));
    await tester.pumpAndSettle();
    expect(find.text('旅の記録'), findsOneWidget);
    // v0.3（D-053）：問いのカードを横にめくる
    expect(find.text('試験に間に合う？'), findsOneWidget);
    await tester.drag(find.byKey(const ValueKey('record_pages')), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const ValueKey('record_pages')), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('SNSに流されなかった？'), findsOneWidget);
    for (final row in ['目的を決めて開いた', '戻ると選んだ', '延長した', '1問から勉強に戻った']) {
      expect(find.text(row), findsOneWidget);
    }
  });

  testWidgets('settings lets the user choose how often to ask before opening', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final bridge = FakeBridge(
      snapshot: AppSnapshot(
        introAccepted: true,
        permissionSummary: const PermissionSummary(
          accessibilityEnabled: true,
          overlayEnabled: true,
          serviceRunning: true,
          lastDetectedApp: '',
          exclusionStatus: '成功',
          timerNotificationsEnabled: true,
        ),
        pauseSummary: const FeaturePauseSummary(description: '一時停止はありません。'),
        purposeCategories: const [],
        purposeItems: const [],
        activityCategories: const [],
        privacyConfiguration: const PrivacyConfiguration(summary: ''),
      ),
    );
    await tester.pumpWidget(NanishiniApp(bridge: bridge));
    await tester.pumpAndSettle();
    await tester.tap(find.text('設定'));
    await tester.pumpAndSettle();
    // 用事から作り直した設定（D-056）：状態カード・守るアプリ・開いたときの流れ（1問→目的→時間が来たら）・試験
    expect(find.text('守っています'), findsOneWidget);
    expect(find.text('一時停止'), findsOneWidget);
    expect(find.text('開いたときの流れ'), findsNothing);
    expect(find.text('時間が来たら'), findsNothing);
    expect(find.text('目指す試験'), findsOneWidget);
    expect(find.text('許可と動作'), findsNothing);
    expect(find.text('めざす検定'), findsNothing);
    expect(find.text('使用する問題冊子'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings_pause')));
    await tester.pumpAndSettle();
    expect(find.text('どのくらい止めますか'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pause_15')));
    await tester.pumpAndSettle();
    expect(bridge.pausedMinutes, [15]);
  });

  testWidgets('動いていない時は、状態カードに直す手順を並べる（D-056）', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final bridge = FakeBridge(
      snapshot: AppSnapshot(
        introAccepted: true,
        permissionSummary: const PermissionSummary(
          accessibilityEnabled: false,
          overlayEnabled: true,
          serviceRunning: false,
          lastDetectedApp: '',
          exclusionStatus: '',
          timerNotificationsEnabled: true,
        ),
        pauseSummary: const FeaturePauseSummary(description: '一時停止はありません。'),
        purposeCategories: const [],
        purposeItems: const [],
        activityCategories: const [],
        privacyConfiguration: const PrivacyConfiguration(summary: ''),
      ),
    );
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: SettingsScreen(bridge: bridge, snapshot: bridge.snapshot, onRefresh: () async {})));
    await tester.pumpAndSettle();
    expect(find.text('許可が必要です'), findsOneWidget);
    expect(find.text('✓ 他のアプリの上に表示'), findsOneWidget);
    expect(find.text('ユーザー補助をオン'), findsOneWidget);
    expect(find.text('開く ›'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_pause')), findsNothing);
  });

  testWidgets('よく開いているアプリを提案し、［守る］で守るアプリに足す（D-057）', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final bridge = FakeBridge(
      snapshot: AppSnapshot(
        introAccepted: true,
        permissionSummary: const PermissionSummary(
          accessibilityEnabled: true,
          overlayEnabled: true,
          serviceRunning: true,
          lastDetectedApp: '',
          exclusionStatus: '',
          timerNotificationsEnabled: true,
        ),
        pauseSummary: const FeaturePauseSummary(description: '一時停止はありません。'),
        purposeCategories: const [],
        purposeItems: const [],
        activityCategories: const [],
        privacyConfiguration: const PrivacyConfiguration(summary: ''),
        targetApps: const [TargetApp(packageName: 'com.google.android.youtube', label: 'YouTube', enabled: true)],
        suggestedApps: const [SuggestedApp(packageName: 'com.android.chrome', label: 'Chrome', opens: 23, minutes: 95)],
      ),
    );
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: SettingsScreen(bridge: bridge, snapshot: bridge.snapshot, onRefresh: () async {})));
    await tester.pumpAndSettle();
    expect(find.text('よく開いているアプリ'), findsOneWidget);
    expect(find.text('Chrome'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('suggest_add_com.android.chrome')));
    await tester.pumpAndSettle();
    expect(bridge.savedTargets.single, {'com.google.android.youtube', 'com.android.chrome'});
  });
}
