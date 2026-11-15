import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/question_engine/question_engine.dart';
import 'package:nanisini/question_engine/repository.dart';
import 'package:nanisini/question_player/gate_screen.dart';
import 'package:nanisini/question_player/pack_practice_screen.dart';
import 'package:nanisini/screens/quiz_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

/// 使うメソッドだけを持つブリッジ。ほかは呼ばれたら失敗させる。
class _Bridge extends NanishiniBridge {
  _Bridge({this.request, this.directory, AppSnapshot? snapshot}) : snap = snapshot;
  final GateRequest? request;
  final String? directory;
  AppSnapshot? snap;
  final finished = <String>[];
  final recorded = <(String, bool)>[];

  @override
  Future<GateRequest?> getGateRequest() async => request;
  @override
  Future<void> finishGate(String action) async => finished.add(action);
  @override
  Future<void> recordReviewAnswer(String id, bool correct) async => recorded.add((id, correct));
  @override
  Future<String> questionPackDirectory() async => directory!;
  @override
  Future<AppSnapshot> loadSnapshot() async => snap!;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

AppSnapshot _snapshot({List<QuestionBook> packBooks = const [], List<ReviewQuestion> packQuestions = const [], Set<String> selected = const {}}) =>
    AppSnapshot(
      introAccepted: true,
      permissionSummary: PermissionSummary.fromMap(const {}),
      pauseSummary: FeaturePauseSummary.fromMap(const {}),
      purposeCategories: const [],
      purposeItems: const [],
      activityCategories: const [],
      privacyConfiguration: PrivacyConfiguration.fromMap(const {}),
      packBooks: packBooks,
      packQuestions: packQuestions,
      selectedQuestionBookIds: selected,
    );

/// 実ファイルの読み書きとテストの時計を交互に進める（読み込み中はくるくるが回り続けるため pumpAndSettle は使えない）。
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  final source = File('examples/all-image-examples-plus-self.cpq.json').readAsStringSync();
  final pack = const QuestionPackCodec().decode(source);
  final packId = pack.packId;

  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('cpq_gate_'));
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('understood (D-048)', () {
    test('correct and self review "できた" count, partial does not', () {
      expect(countsAsUnderstood(const SingleChoiceAnswer('a'), GradeResult(Grade.correct)), isTrue);
      expect(countsAsUnderstood(MultipleChoiceAnswer(['solar']), GradeResult(Grade.partial)), isFalse);
      expect(countsAsUnderstood(const SelfReviewAnswer(attempted: true, rating: SelfRating.correct), GradeResult(Grade.selfReviewed)), isTrue);
      expect(countsAsUnderstood(const SelfReviewAnswer(attempted: true, rating: SelfRating.partial), GradeResult(Grade.selfReviewed)), isFalse);
      expect(countsAsUnderstood(const SelfReviewAnswer(attempted: true), GradeResult(Grade.ungraded)), isFalse);
    });

    test('pack ids round trip like Kotlin PackIndex', () {
      final id = packQuestionId('pack:a', 'Q1');
      expect(isPackId(id), isTrue);
      expect(parsePackQuestionId(id), ('pack:a', 'Q1'));
      expect(parsePackQuestionId(packBookId('pack:a')), isNull);
    });

    test('imported packs count toward the journey road when in use', () {
      final book = QuestionBook(id: packBookId(packId), title: pack.title, createdAt: 0, updatedAt: 0);
      final questions = [
        for (final (i, q) in pack.questions.indexed)
          ReviewQuestion(
            id: packQuestionId(packId, q.id),
            bookId: book.id,
            question: q.prompt,
            answer: '',
            createdAt: 0,
            lastCorrect: i < 3 ? true : (i < 5 ? false : null),
          ),
      ];
      final used = JourneyProgress.from(_snapshot(packBooks: [book], packQuestions: questions, selected: {book.id}));
      expect(used.total, 10);
      expect(used.understood, 3);
      expect(used.attempted, 5);
      final unused = JourneyProgress.from(_snapshot(packBooks: [book], packQuestions: questions));
      expect(unused.total, 0);
      final next = pickNextQuestion(_snapshot(packBooks: [book], packQuestions: questions, selected: {book.id}));
      expect(next!.lastCorrect, isNot(true), reason: 'まだ理解できていない問題を優先');
    });
  });

  group('gate screen (D-049)', () {
    Future<_Bridge> pumpGate(WidgetTester tester, GateRequest? request) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = QuestionPackRepository(dir);
      await tester.runAsync(() => repo.save(pack));
      final bridge = _Bridge(request: request);
      await tester.pumpWidget(GateApp(bridge: bridge, repository: () async => repo));
      await settle(tester);
      return bridge;
    }

    testWidgets('answer, review, then choose to use the app', (tester) async {
      final bridge = await pumpGate(tester, GateRequest(questionId: packQuestionId(packId, 'Q01'), appLabel: 'YouTube'));
      expect(find.text('YouTube の前に、1問'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('option_a')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('player_submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('player_reviewed')));
      await tester.pumpAndSettle();
      expect(bridge.recorded, [(packQuestionId(packId, 'Q01'), true)]);
      await tester.tap(find.byKey(const ValueKey('gate_use')));
      await tester.pump();
      expect(bridge.finished, ['use']);
    });

    testWidgets('can leave without answering', (tester) async {
      final bridge = await pumpGate(tester, GateRequest(questionId: packQuestionId(packId, 'Q05'), appLabel: 'X'));
      await tester.tap(find.byKey(const ValueKey('gate_skip')));
      await tester.pump();
      expect(bridge.finished, ['skip']);
      expect(bridge.recorded, isEmpty);
    });

    testWidgets('missing question does not block: returns to the purpose screen', (tester) async {
      final bridge = await pumpGate(tester, GateRequest(questionId: packQuestionId(packId, 'nope'), appLabel: 'X'));
      expect(bridge.finished, ['use']);
    });

    testWidgets('no request returns immediately', (tester) async {
      final bridge = await pumpGate(tester, null);
      expect(bridge.finished, ['use']);
    });
  });

  testWidgets('home quiz solves an imported pack question with the player', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => QuestionPackRepository(dir).save(pack));
    final book = QuestionBook(id: packBookId(packId), title: pack.title, createdAt: 0, updatedAt: 0);
    final q = ReviewQuestion(id: packQuestionId(packId, 'Q03'), bookId: book.id, question: pack.questions[2].prompt, answer: '', createdAt: 0);
    final snap = _snapshot(packBooks: [book], packQuestions: [q], selected: {book.id});
    final bridge = _Bridge(directory: dir.path, snapshot: snap);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: QuizScreen(bridge: bridge, initial: snap, first: q)));
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('field_capital')), '東京');
    await tester.tap(find.byKey(const ValueKey('player_submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('player_reviewed')));
    await settle(tester);
    expect(bridge.recorded, [(q.id, true)]);
  });
}
