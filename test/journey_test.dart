import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';

ReviewQuestion q(String id, {bool? last, int answers = 0, bool enabled = true, String book = 'b1'}) => ReviewQuestion(
  id: id,
  bookId: book,
  question: id,
  answer: 'a',
  createdAt: 0,
  isEnabled: enabled,
  answerCount: answers,
  lastCorrect: last,
);

AppSnapshot snap(List<ReviewQuestion> qs, {Set<String> selected = const {'b1'}}) => AppSnapshot(
  introAccepted: true,
  permissionSummary: const PermissionSummary(
    accessibilityEnabled: true,
    overlayEnabled: true,
    serviceRunning: true,
    lastDetectedApp: '',
    exclusionStatus: '',
  ),
  pauseSummary: const FeaturePauseSummary(description: ''),
  purposeCategories: const [],
  purposeItems: const [],
  activityCategories: const [],
  privacyConfiguration: const PrivacyConfiguration(summary: ''),
  questionBooks: const [
    QuestionBook(id: 'b1', title: 'A', createdAt: 0, updatedAt: 0),
    QuestionBook(id: 'b2', title: 'B', createdAt: 0, updatedAt: 0),
  ],
  selectedQuestionBookIds: selected,
  reviewQuestions: qs,
);

void main() {
  test('road advances only by understood questions in books in use', () {
    final qs = [
      for (var i = 0; i < 25; i++) q('u$i', last: true, answers: 1),
      for (var i = 0; i < 10; i++) q('w$i', last: false, answers: 2),
      for (var i = 0; i < 5; i++) q('n$i'),
      q('off', enabled: false, last: true, answers: 1),
      q('other', book: 'b2', last: true, answers: 1),
    ];
    final p = JourneyProgress.from(snap(qs));
    expect(p.total, 40);
    expect(p.attempted, 35);
    expect(p.understood, 25);
    expect(p.fraction, 25 / 40);
    expect(p.stageCount, 2);
    expect(p.bookOf('b1')!.stage, 2);
    expect(p.bookOf('b2')!.inUse, isFalse);
  });

  test('next question prefers not yet understood and skips previous', () {
    final s = snap([q('done', last: true), q('a'), q('b')]);
    for (var seed = 0; seed < 20; seed++) {
      final picked = pickNextQuestion(s, previousId: 'a', random: Random(seed));
      expect(picked!.id, 'b');
    }
    expect(pickNextQuestion(snap([q('x')], selected: const {})), isNull);
  });

  test('week counts distinct questions and the last answer of the week', () {
    final now = DateTime(2026, 11, 14, 12); // 土曜
    int at(int day, [int h = 9]) => DateTime(2026, 11, day, h).millisecondsSinceEpoch;
    final log = [
      StudyAnswer(at(9), 'q1', false), // 月
      StudyAnswer(at(9, 10), 'q1', true),
      StudyAnswer(at(10), 'q2', false), // 火
      StudyAnswer(at(8), 'q3', true), // 先週の日曜
    ];
    final w = studyThisWeek(log, now);
    expect(w.attempted, 2);
    expect(w.understood, 1);
    expect(w.days.first.attempted, 1);
    expect(w.days.first.understood, 1);
    expect(weekdayLabel(w.days.first.day), '月');
  });

  test('exam countdown and answer normalization', () {
    final now = DateTime(2026, 11, 14, 23);
    expect(daysUntilExam(const JourneyGoal(examName: 'x', examDate: '2026-11-15'), now), 1);
    expect(daysUntilExam(const JourneyGoal(examName: 'x', examDate: '2026-11-13'), now), isNull);
    expect(daysUntilExam(const JourneyGoal(examName: 'x'), now), isNull);
    expect(isAnswerCorrect('  Abandon ', 'abandon'), isTrue);
    expect(isAnswerCorrect('abolish', 'abandon'), isFalse);
  });

  test('returned count is limited to this week', () {
    final now = DateTime(2026, 11, 14, 12);
    int at(int day) => DateTime(2026, 11, day, 9).millisecondsSinceEpoch;
    expect(returnedThisWeek([at(8), at(9), at(13), at(16)], now), 2);
  });
}
