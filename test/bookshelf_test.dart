import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/journey.dart';
import 'package:nanisini/screens/bookshelf_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

import 'widget_test.dart' show FakeBridge;

AppSnapshot _snapshot({Set<String> selected = const {'b1'}}) => AppSnapshot(
  introAccepted: true,
  permissionSummary: const PermissionSummary(accessibilityEnabled: true, overlayEnabled: true, serviceRunning: true, lastDetectedApp: '', exclusionStatus: '成功'),
  pauseSummary: const FeaturePauseSummary(description: ''),
  purposeCategories: const [],
  purposeItems: const [],
  activityCategories: const [],
  privacyConfiguration: const PrivacyConfiguration(summary: ''),
  journey: const JourneyGoal(examName: '情報処理検定1級'),
  questionBooks: const [
    QuestionBook(id: 'b1', title: '模擬試験', createdAt: 1, updatedAt: 1),
    QuestionBook(id: 'b2', title: '初期問題冊子', createdAt: 2, updatedAt: 2),
  ],
  reviewQuestions: const [
    ReviewQuestion(id: 'q1', bookId: 'b1', question: '1+1', answer: '2', createdAt: 1, answerCount: 1, lastCorrect: true),
    ReviewQuestion(id: 'q2', bookId: 'b1', question: '2+2', answer: '4', createdAt: 1, answerCount: 1, lastCorrect: false),
    ReviewQuestion(id: 'q3', bookId: 'b2', question: '3+3', answer: '6', createdAt: 1),
  ],
  selectedQuestionBookIds: selected,
);

Widget _app(Widget child) => MaterialApp(theme: buildAppTheme(), home: child);

void main() {
  testWidgets('開く前の1問に出す本と出さない本を別の段に並べ、本の画面で切り替える（D-051）', (tester) async {
    final bridge = FakeBridge(snapshot: _snapshot());
    await tester.pumpWidget(_app(BookshelfScreen(bridge: bridge)));
    await tester.pumpAndSettle();

    expect(find.text('情報処理検定1級の本棚'), findsOneWidget);
    expect(find.text('開く前の1問に出す本'), findsOneWidget);
    expect(find.text('開く前の1問に出さない本'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('模擬試験、2問、理解できた1、取り組んだ2、開く前の1問に出す')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('初期問題冊子、1問、理解できた0、取り組んだ0、開く前の1問に出さない')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf_add')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('book_b2')));
    await tester.pumpAndSettle();
    expect(find.text('この本で解く'), findsOneWidget);
    expect(find.text('この本の問題は、開く前の1問に出ません。'), findsOneWidget);
    await tester.tap(find.text('開く前に出す'));
    await tester.pumpAndSettle();
    expect(bridge.snapshot.selectedQuestionBookIds, {'b1', 'b2'});
    expect(find.text('開く前の1問と［出発する］に、この本の問題が出ます。'), findsOneWidget);
  });

  testWidgets('本を増やす入口は3つで、旧形式のAI作成はない', (tester) async {
    final bridge = FakeBridge(snapshot: _snapshot());
    await tester.pumpWidget(_app(BookshelfScreen(bridge: bridge)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shelf_add')));
    await tester.pumpAndSettle();
    for (final k in ['add_ai', 'add_file', 'add_write']) {
      expect(find.byKey(ValueKey(k)), findsOneWidget);
    }
    expect(find.textContaining('旧形式'), findsNothing);
  });

  testWidgets('文字が大きい時は背表紙ではなく行の一覧にする', (tester) async {
    final bridge = FakeBridge(snapshot: _snapshot());
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
      child: _app(BookshelfScreen(bridge: bridge)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('模擬試験'), findsOneWidget);
    expect(find.text('理解できた 1・取り組んだ 2／2問'), findsOneWidget);
  });

  test('本を指定すると、出す／出さないに関係なくその本から出す', () {
    final s = _snapshot();
    for (var i = 0; i < 10; i++) {
      expect(pickNextQuestion(s, bookId: 'b2')!.id, 'q3');
      expect(pickNextQuestion(s)!.bookId, 'b1');
    }
  });

  testWidgets('取り込んだ問題集の本は問題集として削除する（2026-11-20 実機）', (tester) async {
    final base = _snapshot();
    final snap = AppSnapshot(
      introAccepted: true,
      permissionSummary: base.permissionSummary,
      pauseSummary: base.pauseSummary,
      purposeCategories: const [],
      purposeItems: const [],
      activityCategories: const [],
      privacyConfiguration: base.privacyConfiguration,
      questionPacks: const [QuestionPackSummary(id: 'p-uuid', title: '模擬試験問題集', exam: '', questionCount: 1, createdAt: 1)],
      packBooks: const [QuestionBook(id: 'p-uuid', title: '模擬試験問題集', createdAt: 1, updatedAt: 1)],
      selectedQuestionBookIds: const {'p-uuid'},
    );
    final bridge = _DeleteBridge(snap);
    await tester.pumpWidget(_app(BookScreen(bridge: bridge, bookId: 'p-uuid')));
    await tester.pumpAndSettle();
    expect(find.textContaining('AIで作った本'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('book_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('削除').last);
    await tester.pumpAndSettle();
    expect(bridge.deletedPacks, ['p-uuid']);
  });
  testWidgets('自分で作った本は本の画面から問題を足せる。取り込んだ問題集には出さない', (tester) async {
    await tester.pumpWidget(_app(BookScreen(bridge: FakeBridge(snapshot: _snapshot()), bookId: 'b1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('book_add')), findsOneWidget);
    expect(find.text('この本で解く'), findsOneWidget);
  });

}

class _DeleteBridge extends FakeBridge {
  _DeleteBridge(AppSnapshot s) : super(snapshot: s);
  final deletedPacks = <String>[];
  @override
  Future<void> deleteQuestionPack(String id) async => deletedPacks.add(id);
}
