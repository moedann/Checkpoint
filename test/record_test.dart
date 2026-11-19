import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/screens/journey_record_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

import 'widget_test.dart' show FakeBridge;

final now = DateTime(2026, 11, 20, 10);
int ms(DateTime d) => d.millisecondsSinceEpoch;

AppSnapshot snap({List<StudyAnswer> log = const [], List<ReviewQuestion>? qs, String examDate = '2027-03-06'}) => AppSnapshot(
  introAccepted: true,
  permissionSummary: const PermissionSummary(accessibilityEnabled: true, overlayEnabled: true, serviceRunning: true, lastDetectedApp: '', exclusionStatus: '成功'),
  pauseSummary: const FeaturePauseSummary(description: ''),
  purposeCategories: const [],
  purposeItems: const [],
  activityCategories: const [],
  privacyConfiguration: const PrivacyConfiguration(summary: ''),
  journey: JourneyGoal(examName: 'X', examDate: examDate, startedOn: '2026-11-10'),
  questionBooks: const [QuestionBook(id: 'b1', title: '模擬試験', createdAt: 0, updatedAt: 0)],
  selectedQuestionBookIds: const {'b1'},
  reviewQuestions: qs ?? [for (var i = 0; i < 20; i++) ReviewQuestion(id: 'q$i', bookId: 'b1', question: 'Q$i', answer: 'A', createdAt: 0)],
  studyLog: log,
  studyChosenAt: [ms(now)],
);

void main() {
  test('理解できた数の推移は、日ごとの最後の答えで数える', () {
    final log = [
      StudyAnswer(ms(DateTime(2026, 11, 18, 9)), 'a', true),
      StudyAnswer(ms(DateTime(2026, 11, 19, 9)), 'b', true),
      StudyAnswer(ms(DateTime(2026, 11, 19, 20)), 'a', false),
      StudyAnswer(ms(DateTime(2026, 11, 20, 9)), 'x', true), // 使っていない本の問題
    ];
    expect(understoodHistory(log, {'a', 'b'}, DateTime(2026, 11, 17), now), [0, 1, 1, 1]);
  });

  test('今のペースで全問に届く日を見通す', () {
    // 11/10 から10日で10問理解 → 1日1問、残り10問 → 10日後
    final qs = [for (var i = 0; i < 20; i++) ReviewQuestion(id: 'q$i', bookId: 'b1', question: 'Q', answer: 'A', createdAt: 0, answerCount: i < 10 ? 1 : 0, lastCorrect: i < 10 ? true : null)];
    final log = [for (var i = 0; i < 10; i++) StudyAnswer(ms(DateTime(2026, 11, 11 + i, 9)), 'q$i', true)];
    final f = PaceForecast.of(snap(log: log, qs: qs), now);
    expect(f.total, 20);
    expect(f.understood, 10);
    expect(f.reachOn, DateTime(2026, 11, 30));
    expect(f.inTime, isTrue);
  });

  test('間に合わない時は、試験日までに要る1日の問題数を出す', () {
    final qs = [for (var i = 0; i < 20; i++) ReviewQuestion(id: 'q$i', bookId: 'b1', question: 'Q', answer: 'A', createdAt: 0, answerCount: i < 1 ? 1 : 0, lastCorrect: i < 1 ? true : null)];
    final log = [StudyAnswer(ms(DateTime(2026, 11, 19, 9)), 'q0', true)];
    final f = PaceForecast.of(snap(log: log, qs: qs, examDate: '2026-11-25'), now);
    expect(f.inTime, isFalse);
    expect(f.perDay, 4); // 残り19問・5日
  });

  testWidgets('4枚のカードを横にめくり、真ん中に来たカードの数字が数え上がる', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final s = snap();
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: JourneyRecordScreen(bridge: FakeBridge(snapshot: s), snapshot: s, onRefresh: () async {}, now: () => now)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('試験に間に合う？'), findsOneWidget);
    expect(find.bySemanticsLabel('4枚中1枚目'), findsOneWidget);
    for (final q in ['今週はどれだけ解いた？', 'SNSに流されなかった？', 'どこが苦手？']) {
      await tester.drag(find.byKey(const ValueKey('record_pages')), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(find.text(q), findsOneWidget);
    }
    expect(find.bySemanticsLabel('4枚中4枚目'), findsOneWidget);
    expect(find.text('もう一度解きたい問題はありません。'), findsOneWidget);
  });

  testWidgets('アニメーションを減らす設定では動かさない', (tester) async {
    final s = snap();
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true, size: Size(360, 760)),
        child: JourneyRecordScreen(bridge: FakeBridge(snapshot: s), snapshot: s, onRefresh: () async {}, now: () => now),
      ),
    ));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
