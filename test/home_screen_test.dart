import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/screens/home_screen.dart';
import 'package:nanisini/theme/app_theme.dart';
import 'package:nanisini/widgets/journey_art.dart';
import 'widget_test.dart' show FakeBridge, copySnapshot;

final today = DateTime(2026, 11, 14, 10);

AppSnapshot snapshot({bool running = true, bool withQuestions = true, List<StudyAnswer> log = const []}) => AppSnapshot(
  introAccepted: true,
  permissionSummary: PermissionSummary(
    accessibilityEnabled: true,
    overlayEnabled: true,
    serviceRunning: running,
    lastDetectedApp: '',
    exclusionStatus: '成功',
  ),
  pauseSummary: const FeaturePauseSummary(description: ''),
  purposeCategories: const [],
  purposeItems: const [],
  activityCategories: const [],
  privacyConfiguration: const PrivacyConfiguration(summary: ''),
  targetApps: const [TargetApp(packageName: 'browser', label: 'Chrome', enabled: true)],
  journey: const JourneyGoal(examName: '基本情報技術者試験', examDate: '2026-11-24'),
  questionBooks: withQuestions ? const [QuestionBook(id: 'b1', title: '英単語 基礎', createdAt: 0, updatedAt: 0)] : const [],
  selectedQuestionBookIds: withQuestions ? const {'b1'} : const {},
  reviewQuestions: withQuestions
      ? const [
          ReviewQuestion(
            id: 'q1',
            bookId: 'b1',
            question: '（計画などを）断念する\n選択肢A abolish\n選択肢B abandon\n選択肢C absorb',
            answer: 'abandon',
            createdAt: 0,
          ),
        ]
      : const [],
  studyLog: log,
);

class QuizBridge extends FakeBridge {
  QuizBridge(AppSnapshot s) : super(snapshot: s);
  @override
  Future<void> recordReviewAnswer(String id, bool correct) async {
    await super.recordReviewAnswer(id, correct);
    this.snapshot = copySnapshot(
      this.snapshot,
      reviewQuestions: [
        for (final q in this.snapshot.reviewQuestions)
          q.id == id
              ? ReviewQuestion(
                  id: q.id,
                  bookId: q.bookId,
                  question: q.question,
                  answer: q.answer,
                  createdAt: 0,
                  answerCount: q.answerCount + 1,
                  correctCount: q.correctCount + (correct ? 1 : 0),
                  lastCorrect: correct,
                )
              : q,
      ],
      studyLog: [...this.snapshot.studyLog, StudyAnswer(today.millisecondsSinceEpoch, id, correct)],
    );
  }
}

Widget app(Widget home) => MaterialApp(theme: buildAppTheme(), home: home);

/// Pixel 相当の 360×760 で確認する。
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('stopped service is shown before the art and links to settings', (tester) async {
    usePhone(tester);
    var settingsOpened = false;
    final bridge = QuizBridge(snapshot(running: false));
    await tester.pumpWidget(app(HomeScreen(
      bridge: bridge,
      snapshot: snapshot(running: false),
      onRefresh: () async {},
      onOpenSettings: () => settingsOpened = true,
      onOpenBooks: () {},
      now: () => today,
    )));
    await tester.pumpAndSettle();
    expect(find.text('！ 動作の確認が必要です'), findsOneWidget);
    expect(find.text('✓ 動作中'), findsNothing);
    await tester.tap(find.text('設定する'));
    expect(settingsOpened, isTrue);
  });

  testWidgets('healthy home shows journey, footprints and exam countdown', (tester) async {
    usePhone(tester);
    final log = [
      StudyAnswer(today.millisecondsSinceEpoch, 'q1', true),
      StudyAnswer(today.millisecondsSinceEpoch, 'q2', false),
      StudyAnswer(today.subtract(const Duration(days: 1)).millisecondsSinceEpoch, 'q3', true),
    ];
    final s = snapshot(log: log);
    await tester.pumpWidget(app(HomeScreen(
      bridge: QuizBridge(s),
      snapshot: s,
      onRefresh: () async {},
      onOpenSettings: () {},
      onOpenBooks: () {},
      now: () => today,
    )));
    await tester.pumpAndSettle();
    expect(find.text('✓ 動作中'), findsOneWidget);
    // v0.3（D-052）：見出しは検定名と試験までの日数、今日の足あと・旗
    expect(find.text('基本情報技術者試験'), findsOneWidget);
    expect(find.text('試験まで あと 10 日・11月24日（火）', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('今日 足あと2、旗0')), findsOneWidget);
    expect(find.byType(JourneyTrailView), findsOneWidget);
    expect(find.text('英単語 基礎'), findsOneWidget);
  });

  testWidgets('depart answers one question and records it', (tester) async {
    usePhone(tester);
    final s = snapshot();
    final bridge = QuizBridge(s);
    await tester.pumpWidget(app(HomeScreen(
      bridge: bridge,
      snapshot: s,
      onRefresh: () async {},
      onOpenSettings: () {},
      onOpenBooks: () {},
      now: () => today,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('出発する　→'));
    await tester.pumpAndSettle();
    expect(find.text('今日の1問'), findsOneWidget);
    expect(find.text('（計画などを）断念する'), findsOneWidget);
    await tester.tap(find.text('abolish'));
    await tester.pump();
    await tester.tap(find.text('答える'));
    await tester.pumpAndSettle();
    expect(bridge.recordedAnswers, [('q1', false)]);
    expect(find.text('答え合わせ'), findsOneWidget);
    expect(find.text('B　abandon'), findsOneWidget);
    expect(find.text('あなたの答え：abolish'), findsOneWidget);
    await tester.tap(find.text('今日はここまで'));
    await tester.pumpAndSettle();
    expect(find.text('基本情報技術者試験'), findsOneWidget);
  });

  testWidgets('without questions the ticket leads to the books tab', (tester) async {
    usePhone(tester);
    var booksOpened = false;
    final s = snapshot(withQuestions: false);
    await tester.pumpWidget(app(HomeScreen(
      bridge: QuizBridge(s),
      snapshot: s,
      onRefresh: () async {},
      onOpenSettings: () {},
      onOpenBooks: () => booksOpened = true,
      now: () => today,
    )));
    await tester.pumpAndSettle();
    expect(find.text('問題集がまだありません'), findsOneWidget);
    await tester.tap(find.text('問題集を取り込む'));
    expect(booksOpened, isTrue);
  });

  testWidgets('current checkpoint is shown only while a session runs', (tester) async {
    usePhone(tester);
    Widget screen(AppSnapshot s) => app(HomeScreen(
      bridge: QuizBridge(s),
      snapshot: s,
      onRefresh: () async {},
      onOpenSettings: () {},
      onOpenBooks: () {},
      now: () => today,
    ));
    await tester.pumpWidget(screen(snapshot()));
    await tester.pumpAndSettle();
    expect(find.text('いまのチェックポイント（戻る場所）'), findsNothing);

    final running = copySnapshot(snapshot(), activeSession: const ActiveSessionSummary('YouTube', '解説を見る', 360000, '読書'));
    await tester.pumpWidget(screen(running));
    await tester.pumpAndSettle();
    expect(find.text('いまのチェックポイント（戻る場所）'), findsOneWidget);
    expect(find.text('読書'), findsOneWidget);
    // 検定名で補わない
    expect(find.text('基本情報技術者試験の勉強'), findsNothing);
  });
}
