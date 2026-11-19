import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/theme/app_theme.dart';
import 'package:nanisini/widgets/journey_art.dart';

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
}
