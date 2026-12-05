import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/question_pack/grading.dart';
import 'package:nanisini/question_pack/model.dart';
import 'package:nanisini/question_pack/player.dart';
import 'package:nanisini/question_pack/validator.dart';
import 'package:nanisini/theme/app_theme.dart';

final QuestionPack pack = () {
  final r = validateQuestionPackText(File('design/question-engine/v0.2/examples/sample-all-types.cpq.json').readAsStringSync());
  return QuestionPack.fromJson(r.data!);
}();

QuestionUnit unitOf(String id) => pack.units.firstWhere((u) => u.questions.any((q) => q.id == id));

Future<List<AnsweredQuestion>? Function()> pumpUnit(WidgetTester tester, QuestionUnit unit, {int seed = 1}) async {
  List<AnsweredQuestion>? result;
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(body: UnitPlayer(key: UniqueKey(), unit: unit, finishLabel: '開く', random: Random(seed), onFinished: (a) => result = a)),
  ));
  return () => result;
}

Future<void> submit(WidgetTester tester) async {
  await tester.tap(find.text('解答する'));
  await tester.pumpAndSettle();
}

Future<void> chooseDropdown(WidgetTester tester, Finder dropdown, String value) async {
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(value).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('単一選択：未回答は提出できず、正解すると答え合わせに正解と解説が出る', (tester) async {
    final result = await pumpUnit(tester, unitOf('q1'));
    await tester.pump();
    await submit(tester);
    expect(find.text('まだ答えていない欄があります'), findsOneWidget);
    await tester.tap(find.text('RAM'));
    await tester.pump();
    await submit(tester);
    expect(find.text('答え合わせ'), findsOneWidget);
    expect(find.text('正解'), findsOneWidget);
    expect(find.textContaining('揮発性メモリ'), findsOneWidget);
    expect(find.text('  あなたの選択'), findsOneWidget);
    await tester.tap(find.text('開く'));
    await tester.pump();
    final answered = result();
    expect(answered!.single.result.outcome, Outcome.correct);
  });

  testWidgets('選択肢には記号A〜Dが付き、並びは出題ごとに変わる', (tester) async {
    await pumpUnit(tester, unitOf('q1'), seed: 1);
    await tester.pump();
    final first = [for (final t in ['RAM', 'SSD', 'HDD', 'USBメモリ']) tester.getTopLeft(find.text(t)).dy];
    expect(find.text('A．'), findsOneWidget);
    expect(find.text('D．'), findsOneWidget);
    await pumpUnit(tester, unitOf('q1'), seed: 7);
    await tester.pump();
    final second = [for (final t in ['RAM', 'SSD', 'HDD', 'USBメモリ']) tester.getTopLeft(find.text(t)).dy];
    expect(first, isNot(equals(second)));
  });

  testWidgets('複数選択：選び忘れは一部正解になり、過不足を表示する', (tester) async {
    final result = await pumpUnit(tester, unitOf('q2'));
    await tester.pump();
    await tester.tap(find.text('現金'));
    await tester.tap(find.text('売掛金'));
    await tester.pump();
    await submit(tester);
    expect(find.text('一部正解'), findsOneWidget);
    expect(find.text('選び忘れ 1個'), findsOneWidget);
    await tester.tap(find.text('開く'));
    expect(result()!.single.result.outcome, Outcome.partial);
  });

  testWidgets('数値入力：全角でも正解。不正解なら正解を表示する', (tester) async {
    await pumpUnit(tester, unitOf('q3'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '１１');
    await submit(tester);
    expect(find.text('正解'), findsWidgets);
    await pumpUnit(tester, unitOf('q3'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '12');
    await submit(tester);
    expect(find.text('不正解'), findsOneWidget);
    expect(find.text('11'), findsOneWidget);
  });

  testWidgets('表：選択セルと数値セルを埋めて採点し、セルごとの正誤を出す', (tester) async {
    final result = await pumpUnit(tester, unitOf('q5'));
    await tester.pump();
    expect(find.text('借方科目'), findsOneWidget);
    final dropdowns = find.byType(DropdownButton<String>);
    expect(dropdowns, findsNWidgets(2));
    await chooseDropdown(tester, dropdowns.at(0), '仕入');
    await chooseDropdown(tester, find.byType(DropdownButton<String>).at(1), '買掛金');
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '100,000');
    await tester.enterText(fields.at(1), '100000');
    await submit(tester);
    expect(find.text('一部正解'), findsOneWidget);
    expect(find.text('正解：現金'), findsOneWidget);
    await tester.tap(find.text('開く'));
    expect(result()!.single.result.parts, [true, true, false, true]);
  });

  testWidgets('並べ替え：初期の並びは正解と異なり、↑で並べ替えて正解できる', (tester) async {
    final q = unitOf('q6').questions.single as OrderQuestion;
    final result = await pumpUnit(tester, unitOf('q6'));
    await tester.pump();
    List<String> current() {
      final texts = q.items.toList()..sort((a, b) => tester.getTopLeft(find.text(a)).dy.compareTo(tester.getTopLeft(find.text(b)).dy));
      return texts;
    }

    expect(current(), isNot(equals(q.items)));
    for (var target = 0; target < q.items.length; target++) {
      while (current().indexOf(q.items[target]) > target) {
        final card = find.ancestor(of: find.text(q.items[target]), matching: find.byType(Card));
        await tester.tap(find.descendant(of: card, matching: find.byTooltip('上へ')));
        await tester.pump();
      }
    }
    expect(current(), q.items);
    await submit(tester);
    expect(find.text('正解'), findsOneWidget);
    await tester.tap(find.text('開く'));
    expect(result()!.single.result.outcome, Outcome.correct);
  });

  testWidgets('分類：全項目を分けるまで提出できず、正しく分けると正解', (tester) async {
    await pumpUnit(tester, unitOf('q7'));
    await tester.pump();
    final q = unitOf('q7').questions.single as GroupQuestion;
    Future<void> assign(String item, String group) async {
      final card = find.ancestor(of: find.text(item), matching: find.byType(Card));
      await tester.tap(find.descendant(of: card, matching: find.widgetWithText(ChoiceChip, group)));
      await tester.pump();
    }

    await assign('現金', '資産');
    await submit(tester);
    expect(find.text('まだ答えていない欄があります'), findsOneWidget);
    for (final g in q.groups) {
      for (final item in g.items) {
        await assign(item, g.name);
      }
    }
    await submit(tester);
    expect(find.text('正解'), findsOneWidget);
  });

  testWidgets('穴埋め：語群から選び、使った語は他の空欄で選べない', (tester) async {
    await pumpUnit(tester, unitOf('q8'));
    await tester.pump();
    expect(find.text('語群'), findsOneWidget);
    await chooseDropdown(tester, find.byType(DropdownButton<int>).at(0), '複式簿記');
    await tester.tap(find.byType(DropdownButton<int>).at(1));
    await tester.pumpAndSettle();
    final usedItem = tester.widget<DropdownMenuItem<int>>(find.ancestor(of: find.text('複式簿記').last, matching: find.byType(DropdownMenuItem<int>)).last);
    expect(usedItem.enabled, isFalse);
    await tester.tap(find.text('右側').last);
    await tester.pumpAndSettle();
    await submit(tester);
    expect(find.text('一部正解'), findsOneWidget);
    expect(find.text('右側 → 正解：左側'), findsOneWidget);
  });

  testWidgets('本文つきの単位は本文を表示したまま解く', (tester) async {
    await pumpUnit(tester, unitOf('q9'));
    await tester.pump();
    expect(find.text('本文'), findsOneWidget);
    expect(find.textContaining('Ken works at a small bakery'), findsOneWidget);
    await tester.tap(find.text('To have the bread ready before the shop opens.'));
    await tester.pump();
    await submit(tester);
    expect(find.text('本文'), findsOneWidget);
    expect(find.text('正解'), findsOneWidget);
  });

  testWidgets('複数の小問がある単位は順に解いて最後にまとめて答え合わせする', (tester) async {
    final unit = QuestionUnit(passage: '本文テキスト', questions: [
      parseQuestion({'id': 'a', 'type': 'input', 'question': '一つ目', 'explanation': 'x', 'blanks': [{'answers': ['1']}]}, const {}),
      parseQuestion({'id': 'b', 'type': 'input', 'question': '二つ目', 'explanation': 'y', 'blanks': [{'answers': ['2']}]}, const {}),
    ]);
    final result = await pumpUnit(tester, unit);
    await tester.pump();
    expect(find.text('問題 1 / 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1');
    await submit(tester);
    expect(find.text('問題 2 / 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '3');
    await submit(tester);
    expect(find.text('2問中 1問正解'), findsOneWidget);
    expect(find.text('問題1　正解'), findsOneWidget);
    expect(find.text('問題2　不正解'), findsOneWidget);
    await tester.tap(find.text('開く'));
    await tester.pump();
    expect(result()!.map((a) => a.result.outcome).toList(), [Outcome.correct, Outcome.incorrect]);
    expect(find.text('開く'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, '開く')).onPressed, isNull, reason: '二重に完了しない');
  });
}
