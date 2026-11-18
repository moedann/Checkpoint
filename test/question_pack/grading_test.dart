import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/question_pack/grading.dart';
import 'package:nanisini/question_pack/model.dart';
import 'package:nanisini/question_pack/normalize.dart';
import 'package:nanisini/question_pack/validator.dart';

QuestionPack _load(String path) {
  final r = validateQuestionPackText(File(path).readAsStringSync());
  if (!r.ok) throw StateError('見本が検査を通りません: ${r.errors.join('\n')}');
  return QuestionPack.fromJson(r.data!);
}

void main() {
  final pack = _load('design/question-engine/v0.2/examples/sample-all-types.cpq.json');
  T q<T extends PackQuestion>(String id) => pack.questions.firstWhere((e) => e.id == id) as T;

  group('正規化', () {
    test('NFKC・空白・英字の大小', () {
      expect(normalizeAnswer('  ＡＢＣ　ｄｅｆ  '), 'abc def');
      expect(normalizeAnswer('ｷﾐﾂｾｲ'), 'キミツセイ');
      expect(normalizeAnswer('ｶﾞ'), 'ガ');
    });
    test('数値入力', () {
      expect(parseNumberInput('１２０,０００'), 120000);
      expect(parseNumberInput('−5'), -5);
      expect(parseNumberInput('+3.5'), 3.5);
      expect(parseNumberInput('.5'), 0.5);
      expect(parseNumberInput('12円'), isNull);
      expect(parseNumberInput(''), isNull);
      expect(parseNumberInput('1e3'), isNull);
    });
    test('許容誤差', () {
      expect(numberMatches(0.1 + 0.2, 0.3, 0), isTrue);
      expect(numberMatches(10.4, 10, 0.5), isTrue);
      expect(numberMatches(10.6, 10, 0.5), isFalse);
    });
    test('表示用の数値', () {
      expect(formatNumber(100000), '100,000');
      expect(formatNumber(-1234), '-1,234');
      expect(formatNumber(2.5), '2.5');
    });
  });

  group('モデル', () {
    test('全形式を読み込む', () {
      expect(pack.questions.map((e) => e.type).toList(), ['single', 'multiple', 'input', 'input', 'table', 'order', 'group', 'fill', 'single']);
      expect(pack.choiceSets['勘定科目'], contains('仕入'));
    });
    test('本文を共有する問題はまとまる', () {
      final units = pack.units;
      expect(units, hasLength(9));
      expect(units.last.passage, startsWith('Ken works'));
      final p = QuestionPack.fromJson({
        'title': 't', 'exam': 'e',
        'passages': [{'id': 'P1', 'text': '本文'}],
        'questions': [
          {'id': 'a', 'type': 'order', 'passageId': 'P1', 'question': 'q', 'explanation': 'x', 'items': ['1', '2']},
          {'id': 'b', 'type': 'order', 'question': 'q', 'explanation': 'x', 'items': ['1', '2']},
          {'id': 'c', 'type': 'order', 'passageId': 'P1', 'question': 'q', 'explanation': 'x', 'items': ['1', '2']},
        ],
      });
      expect(p.units.map((u) => u.questions.map((e) => e.id).join()).toList(), ['ac', 'b']);
      expect(p.units.first.passage, '本文');
    });
    test('穴埋めの本文を部品に分ける', () {
      final f = q<FillQuestion>('q8');
      expect(f.blanks, ['複式簿記', '左側']);
      expect(f.wordPool, ['複式簿記', '左側', '単式簿記', '右側']);
      expect(f.segments.where((s) => s.blankIndex != null).length, 2);
    });
    test('壊れたデータは例外にする', () {
      expect(() => parseQuestion({'id': 'x', 'type': 'unknown', 'question': 'q', 'explanation': 'e'}, const {}), throwsA(isA<QuestionFormatException>()));
      expect(() => parseQuestion({'id': 'x', 'type': 'single', 'question': 'q', 'explanation': 'e', 'options': 'no'}, const {}), throwsA(isA<QuestionFormatException>()));
    });
  });

  group('採点', () {
    test('単一選択', () {
      final s = q<ChoiceQuestion>('q1');
      expect(gradeQuestion(s, const ChoiceResponse({0})).outcome, Outcome.correct);
      expect(gradeQuestion(s, const ChoiceResponse({1})).outcome, Outcome.incorrect);
      expect(isResponseComplete(s, const ChoiceResponse({})), isFalse);
    });
    test('複数選択の完全一致・部分・不正解', () {
      final m = q<ChoiceQuestion>('q2');
      expect(gradeQuestion(m, const ChoiceResponse({0, 1, 2})).outcome, Outcome.correct);
      expect(gradeQuestion(m, const ChoiceResponse({0, 1})).outcome, Outcome.partial);
      expect(gradeQuestion(m, const ChoiceResponse({0, 1, 2, 3})).outcome, Outcome.partial);
      expect(gradeQuestion(m, const ChoiceResponse({3, 4})).outcome, Outcome.incorrect);
      expect(gradeQuestion(m, const ChoiceResponse({0, 1})).parts, [true, true, false, true, true]);
    });
    test('数値入力は全角・カンマを受け付ける', () {
      final n = q<InputQuestion>('q3');
      expect(gradeQuestion(n, const EntryResponse(['１１'])).outcome, Outcome.correct);
      expect(gradeQuestion(n, const EntryResponse(['12'])).outcome, Outcome.incorrect);
      expect(gradeQuestion(n, const EntryResponse(['十一'])).outcome, Outcome.incorrect);
      expect(isResponseComplete(n, const EntryResponse([' '])), isFalse);
    });
    test('文字入力は正規化して比べる', () {
      final t = q<InputQuestion>('q4');
      expect(gradeQuestion(t, const EntryResponse([' 機密性 '])).outcome, Outcome.correct);
      expect(gradeQuestion(t, const EntryResponse(['完全性'])).outcome, Outcome.incorrect);
    });
    test('表はセルごとに採点する', () {
      final t = q<TableQuestion>('q5');
      expect(t.entryPositions, [(0, 0), (0, 1), (0, 2), (0, 3)]);
      expect(gradeQuestion(t, const TableResponse(['仕入', '100,000', '現金', '１０００００'])).outcome, Outcome.correct);
      final partial = gradeQuestion(t, const TableResponse(['仕入', '100000', '買掛金', '100000']));
      expect(partial.outcome, Outcome.partial);
      expect(partial.parts, [true, true, false, true]);
    });
    test('並べ替え', () {
      final o = q<OrderQuestion>('q6');
      expect(gradeQuestion(o, const OrderResponse([0, 1, 2, 3])).outcome, Outcome.correct);
      expect(gradeQuestion(o, const OrderResponse([1, 0, 2, 3])).outcome, Outcome.partial);
      expect(gradeQuestion(o, const OrderResponse([3, 2, 1, 0])).outcome, Outcome.incorrect);
    });
    test('分類', () {
      final g = q<GroupQuestion>('q7');
      expect(groupItems(g).map((e) => e.$2).toList(), [0, 0, 0, 1, 1]);
      expect(gradeQuestion(g, const GroupResponse([0, 0, 0, 1, 1])).outcome, Outcome.correct);
      expect(gradeQuestion(g, const GroupResponse([0, 0, 1, 1, 1])).outcome, Outcome.partial);
      expect(isResponseComplete(g, const GroupResponse([0, 0, 0, 1, null])), isFalse);
    });
    test('穴埋めは語の文字で判定する（同じ語が2か所でも入れ替え可）', () {
      final f = q<FillQuestion>('q8');
      expect(gradeQuestion(f, const FillResponse([0, 1])).outcome, Outcome.correct);
      expect(gradeQuestion(f, const FillResponse([2, 1])).outcome, Outcome.partial);
      final dup = parseQuestion({'id': 'd', 'type': 'fill', 'question': 'q', 'explanation': 'e', 'text': '[[A]]と[[A]]'}, const {}) as FillQuestion;
      expect(gradeQuestion(dup, const FillResponse([1, 0])).outcome, Outcome.correct);
    });
    test('形式が合わない回答は例外', () {
      expect(() => gradeQuestion(q<OrderQuestion>('q6'), const ChoiceResponse({0})), throwsArgumentError);
    });
    test('正解の表示', () {
      expect(correctAnswerText(const NumberAnswerSpec(number: 100000, unit: '円')), '100,000円');
      expect(correctAnswerText(const NumberAnswerSpec(number: 10, tolerance: 0.5)), '10（±0.5）');
      expect(correctAnswerText(const TextAnswerSpec(answers: ['機密性', 'きみつせい'])), '機密性 / きみつせい');
    });
  });

  test('Haikuが作った試験出力はすべてモデルにできる', () {
    for (final f in Directory('design/question-engine/v0.2/trials/outputs').listSync().whereType<File>()) {
      final r = validateQuestionPackText(f.readAsStringSync());
      if (!r.ok) continue;
      final p = QuestionPack.fromJson(r.data!);
      expect(p.questions, isNotEmpty, reason: f.path);
      expect(p.units.expand((u) => u.questions).length, p.questions.length);
    }
  });
}
