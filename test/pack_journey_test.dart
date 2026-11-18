import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/screens/quiz_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

/// AI で作った問題集（JSON v2）を旅の道とホームの1問につなぐ（D-048）。
class _Bridge extends NanishiniBridge {
  _Bridge(this.snap, this.json);
  final AppSnapshot snap;
  final String json;
  final recorded = <String, Map<String, String>>{};
  @override
  Future<AppSnapshot> loadSnapshot() async => snap;
  @override
  Future<String> getQuestionPackJson(String id) async => json;
  @override
  Future<void> recordQuestionPackResults(String packId, Map<String, String> outcomes) async => recorded[packId] = outcomes;
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

AppSnapshot _snap(List<QuestionBook> books, List<ReviewQuestion> qs, Set<String> selected) => AppSnapshot(
  introAccepted: true,
  permissionSummary: PermissionSummary.fromMap(const {}),
  pauseSummary: FeaturePauseSummary.fromMap(const {}),
  purposeCategories: const [],
  purposeItems: const [],
  activityCategories: const [],
  privacyConfiguration: PrivacyConfiguration.fromMap(const {}),
  packBooks: books,
  packQuestions: qs,
  selectedQuestionBookIds: selected,
);

void main() {
  final json = File('design/question-engine/v0.2/examples/sample-all-types.cpq.json').readAsStringSync();
  const book = QuestionBook(id: 'p1', title: '見本', createdAt: 0, updatedAt: 0);
  ReviewQuestion q(String id, {bool? last}) =>
      ReviewQuestion(id: packQuestionId('p1', id), bookId: 'p1', question: id, answer: '', createdAt: 0, lastCorrect: last, answerCount: last == null ? 0 : 1);

  test('AI packs count toward the journey only when in use', () {
    final qs = [q('q1', last: true), q('q2', last: false), q('q3')];
    final used = JourneyProgress.from(_snap([book], qs, {'p1'}));
    expect((used.total, used.attempted, used.understood), (3, 2, 1));
    expect(JourneyProgress.from(_snap([book], qs, {})).total, 0);
  });

  testWidgets('home quiz solves a v2 question and records the result', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final first = q('q1');
    final snap = _snap([book], [first], {'p1'});
    final bridge = _Bridge(snap, json);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: QuizScreen(bridge: bridge, initial: snap, first: first)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RAM'));
    await tester.pump();
    await tester.tap(find.text('解答する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('次の1問'));
    await tester.pumpAndSettle();
    expect(bridge.recorded, {'p1': {'q1': 'correct'}});
  });
}
