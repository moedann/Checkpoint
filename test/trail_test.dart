import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/theme/app_theme.dart';
import 'package:nanisini/widgets/trail_view.dart';

final now = DateTime(2026, 11, 20, 10);
int ms(DateTime d) => d.millisecondsSinceEpoch;

void main() {
  test('いまの場所は試験までの日数で決まり、勉強の量では動かない（D-052）', () {
    const goal = JourneyGoal(examName: '情報処理検定1級', examDate: '2027-03-06', startedOn: '2026-10-31');
    final none = Trail.of(goal, const [], const {}, now);
    final lots = Trail.of(goal, [for (var i = 0; i < 50; i++) StudyAnswer(ms(now), 'q$i', true)], const {}, now);
    expect(none.totalDays, 126);
    expect(none.todayIndex, 20);
    expect(lots.todayIndex, 20);
    expect(daysUntilExam(goal, now), 106);
    expect(none.hasSummit, isTrue);
  });

  test('前の日の足あとと旗が日ごとに残る', () {
    const goal = JourneyGoal(examName: 'X', examDate: '2027-03-06', startedOn: '2026-11-17');
    final log = [
      StudyAnswer(ms(DateTime(2026, 11, 17, 9)), 'a', true),
      StudyAnswer(ms(DateTime(2026, 11, 17, 21)), 'b', false),
      StudyAnswer(ms(DateTime(2026, 11, 19, 8)), 'a', true),
      StudyAnswer(ms(DateTime(2026, 11, 20, 8)), 'c', true),
    ];
    final t = Trail.of(goal, log, {DateTime(2026, 11, 18): 2, DateTime(2026, 11, 20): 1}, now);
    expect([for (final d in t.days) d.attempted], [2, 0, 1, 1]);
    expect([for (final d in t.days) d.checkpoints], [0, 2, 0, 1]);
    expect(t.today.day, DateTime(2026, 11, 20));
  });

  test('試験日が無い時は直近30日、ふもとの日が無い時は今日から', () {
    final window = Trail.of(const JourneyGoal(examName: 'X'), const [], const {}, now);
    expect(window.totalDays, 30);
    expect(window.todayIndex, 29);
    expect(window.hasSummit, isFalse);
    final fresh = Trail.of(const JourneyGoal(examName: 'X', examDate: '2027-03-06'), const [], const {}, now);
    expect(fresh.todayIndex, 0);
    expect(fresh.totalDays, 106);
  });

  test('試験日を過ぎたら山頂で止まる', () {
    const goal = JourneyGoal(examName: 'X', examDate: '2026-11-10', startedOn: '2026-11-01');
    final t = Trail.of(goal, const [], const {}, now);
    expect(t.todayIndex, t.totalDays);
  });

  testWidgets('アニメーションを減らす設定では歩かずに描く', (tester) async {
    const goal = JourneyGoal(examName: 'X', examDate: '2027-03-06', startedOn: '2026-10-31');
    final t = Trail.of(goal, const [], const {}, now);
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery(data: const MediaQueryData(disableAnimations: true), child: Scaffold(body: JourneyTrailView(trail: t))),
    ));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('開いた時は登山者が歩き、やがて止まる', (tester) async {
    const goal = JourneyGoal(examName: 'X', examDate: '2027-03-06', startedOn: '2026-10-31');
    final t = Trail.of(goal, const [], const {}, now);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(body: JourneyTrailView(trail: t))));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('ふもとから山頂まで、どの日も絵が崩れずに描ける（rev3、D-055）', (tester) async {
    for (final theme in [buildAppTheme(), buildAppTheme(brightness: Brightness.dark)]) {
      for (final day in [0, 5, 20, 30, 34, 38, 42, 46, 50, 55, 59, 60]) {
        final t = Trail(
          start: DateTime(2026, 11, 11),
          totalDays: 60,
          todayIndex: day,
          days: [for (var i = 0; i <= day; i++) TrailDay(DateTime(2026, 11, 11 + i), i % 4, i % 3 == 0 ? 1 : 0)],
          hasSummit: true,
        );
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: MediaQuery(data: const MediaQueryData(disableAnimations: true), child: Scaffold(body: JourneyTrailView(key: ValueKey(day), trail: t))),
        ));
        expect(tester.takeException(), isNull, reason: '$day日目');
      }
    }
  });

  testWidgets('いまの場所を札と読み上げで伝え、右上の地図から全体の道を開く', (tester) async {
    final t = Trail(
      start: DateTime(2026, 11, 11),
      totalDays: 60,
      todayIndex: 10,
      days: [for (var i = 0; i <= 10; i++) TrailDay(DateTime(2026, 11, 11 + i), i.isEven ? 2 : 0, i == 10 ? 1 : 0)],
      hasSummit: true,
    );
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(body: SingleChildScrollView(child: JourneyTrailView(trail: t)))));
    await tester.pumpAndSettle();
    expect(find.text('いま 11日目 / 61日', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('今日 足あと2、旗1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('trail_map')));
    await tester.pumpAndSettle();
    expect(find.text('全体の道'), findsOneWidget);
    expect(find.text('6日'), findsOneWidget); // 勉強した日
    expect(find.text('1本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('試験日が無い時は山頂・札・地図を出さない', (tester) async {
    final t = Trail.of(const JourneyGoal(examName: 'X'), const [], const {}, now);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: Scaffold(body: JourneyTrailView(trail: t))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trail_map')), findsNothing);
    expect(find.textContaining('日目'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
