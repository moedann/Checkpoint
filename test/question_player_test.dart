import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/question_engine/question_engine.dart';
import 'package:nanisini/question_player/pack_practice_screen.dart';
import 'package:nanisini/question_player/question_player.dart';
import 'package:nanisini/theme/app_theme.dart';

void main() {
  final pack = const QuestionPackCodec().decode(File('examples/all-image-examples-plus-self.cpq.json').readAsStringSync());
  Question question(String id) => pack.questions.firstWhere((q) => q.id == id);

  void tallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<List<GradeResult>> pump(WidgetTester tester, String id) async {
    tallScreen(tester);
    final reviewed = <GradeResult>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: QuestionPlayer(question: question(id), onReviewed: (_, r) => reviewed.add(r))),
      ),
    );
    return reviewed;
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('player_submit')));
    await tester.pumpAndSettle();
  }

  String grade(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('player_grade'))).data!;

  testWidgets('single choice blocks empty submit, then grades and reports review', (tester) async {
    final reviewed = await pump(tester, 'Q01');
    await submit(tester);
    expect(find.byKey(const ValueKey('player_problem')), findsOneWidget);
    expect(find.byKey(const ValueKey('player_grade')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('option_b')));
    await tester.pump();
    await submit(tester);
    expect(grade(tester), 'ちがいました');
    expect(find.text('地球は太陽のまわりを回っている。'), findsOneWidget, reason: '正答を選択肢の文で示す');
    await tester.tap(find.byKey(const ValueKey('player_reviewed')));
    expect(reviewed.single.grade, Grade.incorrect, reason: '不正解でも答え合わせを見れば先へ進める');
  });

  testWidgets('multiple choice shows partial and missed options', (tester) async {
    await pump(tester, 'Q02');
    await tester.tap(find.byKey(const ValueKey('option_solar')));
    await tester.tap(find.byKey(const ValueKey('option_oil')));
    await tester.pump();
    await submit(tester);
    expect(grade(tester), '一部正解');
    expect(find.text('選び忘れ'), findsNWidgets(2));
    expect(find.text('正答ではない'), findsOneWidget);
  });

  testWidgets('entry accepts full-width text and validates numbers', (tester) async {
    await pump(tester, 'Q03');
    await tester.enterText(find.byKey(const ValueKey('field_capital')), '東京都');
    await submit(tester);
    expect(grade(tester), '正解');
  });

  testWidgets('number entry rejects non-numbers before grading', (tester) async {
    await pump(tester, 'Q03B');
    await tester.enterText(find.byKey(const ValueKey('field_calculation')), 'ごじゅうろく');
    await submit(tester);
    expect(find.byKey(const ValueKey('player_problem')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('field_calculation')), '５６');
    await submit(tester);
    expect(grade(tester), '正解');
  });

  testWidgets('grid grades each input cell', (tester) async {
    await pump(tester, 'Q04');
    await tester.enterText(find.byKey(const ValueKey('cell_sales_mar')), '150000');
    await tester.enterText(find.byKey(const ValueKey('cell_cost_mar')), '90000');
    await tester.enterText(find.byKey(const ValueKey('cell_profit_mar')), '50000');
    await submit(tester);
    expect(grade(tester), '一部正解');
    expect(find.text('利益（円）・3月'), findsOneWidget);
    expect(find.textContaining('正答 60000'), findsOneWidget);
  });

  testWidgets('ordering works with up/down buttons without dragging', (tester) async {
    await pump(tester, 'Q05');
    await tester.tap(find.byKey(const ValueKey('up_planning')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('up_planning')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('up_design')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('up_production')));
    await tester.pump();
    await submit(tester);
    expect(grade(tester), '正解');
  });

  testWidgets('grouping requires every item and grades per item', (tester) async {
    await pump(tester, 'Q06');
    await tester.tap(find.byKey(const ValueKey('group_apple_fruit')));
    await tester.pump();
    await submit(tester);
    expect(find.byKey(const ValueKey('player_problem')), findsOneWidget);
    for (final (item, g) in [('mandarin', 'fruit'), ('cucumber', 'vegetable'), ('tomato', 'fruit')]) {
      await tester.tap(find.byKey(ValueKey('group_${item}_$g')));
      await tester.pump();
    }
    await submit(tester);
    expect(grade(tester), '一部正解');
  });

  testWidgets('word bank fills blanks from the token list', (tester) async {
    await pump(tester, 'Q07');
    Future<void> choose(String blank, String label) async {
      await tester.tap(find.byKey(ValueKey('blank_$blank')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await choose('A', '東京');
    await choose('B', '大阪');
    await submit(tester);
    expect(grade(tester), '正解');
  });

  testWidgets('self review shows the model answer and never auto-grades', (tester) async {
    final reviewed = await pump(tester, 'Q08');
    expect(find.text('模範解答'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('player_attempted')));
    await tester.pumpAndSettle();
    expect(find.text('2x = 8、したがって x = 4'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player_reviewed')));
    expect(reviewed.single.grade, Grade.ungraded, reason: '評価しなければ正解扱いにしない');
  });

  testWidgets('self review rating is recorded as self reviewed', (tester) async {
    final reviewed = await pump(tester, 'Q08');
    await tester.tap(find.byKey(const ValueKey('player_attempted')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rating_partial')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('player_reviewed')));
    expect(reviewed.single.grade, Grade.selfReviewed);
  });

  testWidgets('practice screen walks through the pack in order', (tester) async {
    tallScreen(tester);
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: PackPracticeScreen(load: () async => pack)),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / ${pack.questions.length}'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('option_a')));
    await tester.pump();
    await submit(tester);
    await tester.tap(find.byKey(const ValueKey('player_reviewed')));
    await tester.pumpAndSettle();
    expect(find.text('2 / ${pack.questions.length}'), findsOneWidget);
  });

  test('bundled sample pack is the same as the example file', () {
    expect(
      File(samplePackAsset).readAsStringSync(),
      File('examples/all-image-examples-plus-self.cpq.json').readAsStringSync(),
    );
  });
}
