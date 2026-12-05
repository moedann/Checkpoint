import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:nanisini/bridge.dart';
import 'package:nanisini/main.dart';
import 'package:nanisini/screens/settings_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

class FakeBridge extends NanishiniBridge {
  FakeBridge({required this.snapshot});

  StartApps startApps = const StartApps(usageAccess: false, apps: []);
  int usageOpened = 0;
  final goalKinds = <String>[];
  @override
  Future<StartApps> loadStartApps() async => startApps;
  @override
  Future<void> openUsageAccessSettings() async => usageOpened += 1;
  @override
  Future<void> setGoalKind(String kind) async => goalKinds.add(kind);
  final shared = <String>[];
  @override
  Future<bool> shareText(String text) async {
    shared.add(text);
    return true;
  }

  final addedPacks = <Map<String, Object>>[];
  @override
  Future<String> addQuestionPack({required String title, required String exam, required int questionCount, required String json}) async {
    addedPacks.add({'title': title, 'exam': exam, 'questionCount': questionCount});
    return 'pack-1';
  }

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
  PermissionSummary? permissionSummary,
}) => AppSnapshot(
  introAccepted: introAccepted ?? s.introAccepted,
  checkpointEnabled: s.checkpointEnabled,
  reviewCaptchaEnabled: s.reviewCaptchaEnabled,
  permissionSummary: permissionSummary ?? s.permissionSummary,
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

    final clipboard = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      if (call.method == 'Clipboard.getData') return clipboard.isEmpty ? null : {'text': clipboard.last};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(NanishiniApp(bridge: bridge));
    await tester.pumpAndSettle();

    // ① ようこそ（D-058）
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('チェックポイントへ\nようこそ'), findsOneWidget);
    await tap('onb_start');
    // ② 使用状況へのアクセス。断る選択肢はない
    expect(find.text('「使用状況へのアクセス」で'), findsOneWidget);
    expect(find.text('見せずに自分で選ぶ'), findsNothing);
    await tap('onb_usage');
    expect(bridge.usageOpened, 1);
    // 設定でオンにして戻ると、使用時間から選んだ状態で守るアプリへ
    bridge.startApps = const StartApps(
      usageAccess: true,
      apps: [
        StartApp(packageName: 'com.google.android.youtube', label: 'YouTube', minutes: 320, selected: true),
        StartApp(packageName: 'com.instagram.android', label: 'Instagram', minutes: 32, selected: false),
      ],
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('この1つを守る'), findsOneWidget);
    expect(find.text('5時間20分'), findsOneWidget);
    // ‹ で前の画面へ戻れる
    await tap('onb_back');
    expect(find.text('次へ'), findsOneWidget);
    await tap('onb_usage');
    await tap('pick_com.instagram.android');
    expect(find.text('この2つを守る'), findsOneWidget);
    await tap('onb_apps');
    expect(bridge.savedTargets.single, {'com.google.android.youtube', 'com.instagram.android'});
    // ④ 試してみる：本物と同じ画面を順に通す
    await tap('trial_app');
    expect(find.text('YouTube の前に、1問'), findsOneWidget);
    await tester.tap(find.text('富士山'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('解答する'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '次へ'));
    await tester.pumpAndSettle();
    expect(find.text('このあとは？'), findsOneWidget);
    await tap('trial_use');
    expect(find.text('何しに開く？'), findsOneWidget);
    await tap('trial_purpose_調べ事');
    await tap('trial_time_15');
    await tap('trial_time_ok');
    expect(find.text('終わったらどこに戻る？'), findsOneWidget);
    await tap('trial_open');
    expect(find.text('15分たちました'), findsOneWidget);
    expect(find.text('チェックポイント：勉強'), findsOneWidget);
    await tap('trial_achieved');
    expect(find.text('勉強に戻ろう'), findsOneWidget);
    await tap('trial_next');
    // ⑤ 伸ばしたいこと → ⑥ 問題を作る（D-059）
    expect(find.text('いま、何を\n伸ばしたい？'), findsOneWidget);
    await tap('goal_exam');
    await tap('onb_goal');
    expect(bridge.goalKinds, ['exam']);
    expect(find.text('どの試験の\n問題を作る？'), findsOneWidget);
    expect(find.text('あとで作る'), findsNothing);
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('onb_make'))).onPressed, isNull, reason: '試験名がないと頼めない');
    await tap('make_pick_ITパスポート');
    await tap('onb_make');
    expect(bridge.shared.single, contains('ITパスポート'));
    expect(clipboard.single, bridge.shared.single);
    // AIの答えでないもの（プロンプトのまま）を貼ると案内する
    await tap('onb_paste');
    expect(find.text('AIの答えをコピーしてから押してください'), findsOneWidget);
    // 壊れた答えは直してもらう
    clipboard.add('{"format": "checkpoint-question-pack", "version": 2, "questions": [');
    await tap('onb_paste');
    expect(find.text('答えが途中で切れています'), findsOneWidget);
    await tap('onb_fix');
    expect(bridge.shared.length, 2);
    // 正しい答えを貼ると登録して、作った1問目を解く
    clipboard.add(_madePack);
    await tap('onb_paste');
    expect(bridge.addedPacks.single['exam'], 'ITパスポート');
    expect(bridge.savedGoals.last.examName, 'ITパスポート');
    expect(find.text('こんな1問が出ます'), findsOneWidget);
    expect(find.text('CPUの日本語名はどれか。'), findsOneWidget);
    await tester.tap(find.text('中央処理装置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('解答する'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '次へ'));
    await tester.pumpAndSettle();
    // ⑦ 許可：残っている通知だけ。許可して戻ると完了へ
    expect(find.text('「通知」で'), findsOneWidget);
    await tap('onb_perm');
    bridge.snapshot = copySnapshot(
      bridge.snapshot,
      permissionSummary: const PermissionSummary(
        accessibilityEnabled: true,
        overlayEnabled: true,
        serviceRunning: true,
        lastDetectedApp: '',
        exclusionStatus: '成功',
        timerNotificationsEnabled: true,
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    // ⑧ 完了
    expect(find.text('準備できました'), findsOneWidget);
    expect(find.text('ITパスポート・1問'), findsOneWidget);
    await tap('accept_intro_button');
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

const _madePack = '''{
  "format": "checkpoint-question-pack",
  "version": 2,
  "title": "ITパスポート 基本",
  "exam": "ITパスポート",
  "questionCount": 1,
  "questions": [
    {
      "id": "q1",
      "type": "single",
      "question": "CPUの日本語名はどれか。",
      "explanation": "CPUは中央処理装置である。",
      "options": [
        { "text": "中央処理装置", "correct": true },
        { "text": "主記憶装置", "correct": false }
      ]
    }
  ]
}''';
