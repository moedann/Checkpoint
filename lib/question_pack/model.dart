import 'validator.dart' show blankPattern;

/// 検査済みの問題JSON v2 から作る問題モデル。
/// 検査（validator.dart）を通ったデータだけを渡す前提だが、ゲートで保存済みデータを
/// 読むときに壊れていても落ちないよう、想定外の形は [QuestionFormatException] にする。

class QuestionFormatException implements Exception {
  QuestionFormatException(this.message);
  final String message;
  @override
  String toString() => 'QuestionFormatException: $message';
}

sealed class AnswerSpec {
  const AnswerSpec({this.label});
  final String? label;
}

class TextAnswerSpec extends AnswerSpec {
  const TextAnswerSpec({super.label, required this.answers});
  final List<String> answers;
}

class NumberAnswerSpec extends AnswerSpec {
  const NumberAnswerSpec({super.label, required this.number, this.tolerance = 0, this.unit});
  final num number;
  final num tolerance;
  final String? unit;
}

sealed class TableCell {
  const TableCell();
}

class FixedCell extends TableCell {
  const FixedCell(this.text);
  final String text;
}

class EntryCell extends TableCell {
  const EntryCell(this.spec);
  final AnswerSpec spec;
}

class SelectCell extends TableCell {
  const SelectCell({required this.answer, required this.choices});
  final String answer;
  final List<String> choices;
}

class ChoiceOption {
  const ChoiceOption(this.text, this.correct);
  final String text;
  final bool correct;
}

class GroupSpec {
  const GroupSpec(this.name, this.items);
  final String name;
  final List<String> items;
}

/// 穴埋め本文の部品。[blankIndex] が null なら固定の文字。
class FillSegment {
  const FillSegment.text(this.text) : blankIndex = null;
  const FillSegment.blank(int this.blankIndex) : text = '';
  final String text;
  final int? blankIndex;
}

sealed class PackQuestion {
  const PackQuestion({required this.id, required this.question, required this.explanation, this.passageId});
  final String id;
  final String question;
  final String explanation;
  final String? passageId;
  String get type;
}

class ChoiceQuestion extends PackQuestion {
  const ChoiceQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.multiple, required this.options});
  final bool multiple;
  final List<ChoiceOption> options;
  @override
  String get type => multiple ? 'multiple' : 'single';
}

class InputQuestion extends PackQuestion {
  const InputQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.blanks});
  final List<AnswerSpec> blanks;
  @override
  String get type => 'input';
}

class TableQuestion extends PackQuestion {
  const TableQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.columns, required this.rows});
  final List<String> columns;
  final List<List<TableCell>> rows;
  @override
  String get type => 'table';

  /// 入力セルの位置（行, 列）を上から順に。
  List<(int, int)> get entryPositions => [
        for (var r = 0; r < rows.length; r++)
          for (var c = 0; c < rows[r].length; c++)
            if (rows[r][c] is! FixedCell) (r, c),
      ];
}

class OrderQuestion extends PackQuestion {
  const OrderQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.items});

  /// 正しい順。
  final List<String> items;
  @override
  String get type => 'order';
}

class GroupQuestion extends PackQuestion {
  const GroupQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.groups});
  final List<GroupSpec> groups;
  @override
  String get type => 'group';
}

class FillQuestion extends PackQuestion {
  const FillQuestion({required super.id, required super.question, required super.explanation, super.passageId, required this.segments, required this.blanks, required this.extraWords});
  final List<FillSegment> segments;

  /// 空欄ごとの正解の語（本文の順）。
  final List<String> blanks;
  final List<String> extraWords;
  @override
  String get type => 'fill';

  /// 語群：空欄の正解（出現ごと）＋誤りの語。
  List<String> get wordPool => [...blanks, ...extraWords];
}

/// 一度に続けて出題するまとまり。本文を共有する問題は1つの単位になる。
class QuestionUnit {
  const QuestionUnit({required this.questions, this.passage});
  final String? passage;
  final List<PackQuestion> questions;
}

class QuestionPack {
  const QuestionPack({required this.title, required this.exam, required this.passages, required this.choiceSets, required this.questions});
  final String title;
  final String exam;
  final Map<String, String> passages;
  final Map<String, List<String>> choiceSets;
  final List<PackQuestion> questions;

  factory QuestionPack.fromJson(Map<String, dynamic> json) {
    final passages = <String, String>{
      for (final p in _list(json['passages'])) _str(_map(p)['id']): _str(_map(p)['text']),
    };
    final choiceSets = parseChoiceSets(json['choiceSets']);
    return QuestionPack(
      title: _str(json['title']),
      exam: _str(json['exam']),
      passages: passages,
      choiceSets: choiceSets,
      questions: [for (final q in _list(json['questions'])) parseQuestion(_map(q), choiceSets)],
    );
  }

  /// 本文を共有する問題をまとめた出題単位（最初に出てきた位置の順）。
  List<QuestionUnit> get units {
    final result = <QuestionUnit>[];
    final byPassage = <String, List<PackQuestion>>{};
    for (final q in questions) {
      final pid = q.passageId;
      if (pid == null) {
        result.add(QuestionUnit(questions: [q]));
      } else if (byPassage.containsKey(pid)) {
        byPassage[pid]!.add(q);
      } else {
        final list = [q];
        byPassage[pid] = list;
        result.add(QuestionUnit(questions: list, passage: passages[pid]));
      }
    }
    return result;
  }
}

Map<String, List<String>> parseChoiceSets(Object? raw) => {
      for (final s in _list(raw)) _str(_map(s)['id']): [for (final c in _list(_map(s)['choices'])) _str(c)],
    };

PackQuestion parseQuestion(Map<String, dynamic> q, Map<String, List<String>> choiceSets) {
  final id = _str(q['id']);
  final question = _str(q['question']);
  final explanation = _str(q['explanation']);
  final passageId = q['passageId'] as String?;
  switch (q['type']) {
    case 'single':
    case 'multiple':
      return ChoiceQuestion(
        id: id, question: question, explanation: explanation, passageId: passageId,
        multiple: q['type'] == 'multiple',
        options: [for (final o in _list(q['options'])) ChoiceOption(_str(_map(o)['text']), _map(o)['correct'] == true)],
      );
    case 'input':
      return InputQuestion(
        id: id, question: question, explanation: explanation, passageId: passageId,
        blanks: [for (final b in _list(q['blanks'])) _parseSpec(_map(b))],
      );
    case 'table':
      return TableQuestion(
        id: id, question: question, explanation: explanation, passageId: passageId,
        columns: [for (final c in _list(q['columns'])) _str(c)],
        rows: [
          for (final row in _list(q['rows']))
            [for (final cell in _list(row)) _parseCell(cell, choiceSets)],
        ],
      );
    case 'order':
      return OrderQuestion(id: id, question: question, explanation: explanation, passageId: passageId, items: [for (final i in _list(q['items'])) _str(i)]);
    case 'group':
      return GroupQuestion(
        id: id, question: question, explanation: explanation, passageId: passageId,
        groups: [for (final g in _list(q['groups'])) GroupSpec(_str(_map(g)['name']), [for (final i in _list(_map(g)['items'])) _str(i)])],
      );
    case 'fill':
      final text = _str(q['text']);
      final segments = <FillSegment>[];
      final blanks = <String>[];
      var last = 0;
      for (final m in blankPattern.allMatches(text)) {
        if (m.start > last) segments.add(FillSegment.text(text.substring(last, m.start)));
        segments.add(FillSegment.blank(blanks.length));
        blanks.add(m.group(1)!.trim());
        last = m.end;
      }
      if (last < text.length) segments.add(FillSegment.text(text.substring(last)));
      if (blanks.isEmpty) throw QuestionFormatException('fill に空欄がありません');
      return FillQuestion(
        id: id, question: question, explanation: explanation, passageId: passageId,
        segments: segments, blanks: blanks,
        extraWords: [for (final w in _list(q['extraWords'])) _str(w)],
      );
  }
  throw QuestionFormatException('未知の type: ${q['type']}');
}

AnswerSpec _parseSpec(Map<String, dynamic> b) {
  final label = b['label'] as String?;
  if (b.containsKey('number')) {
    final n = b['number'];
    final t = b['tolerance'] ?? 0;
    if (n is! num || t is! num) throw QuestionFormatException('number が数値ではありません');
    return NumberAnswerSpec(label: label, number: n, tolerance: t, unit: b['unit'] as String?);
  }
  final answers = [for (final a in _list(b['answers'])) _str(a)];
  if (answers.isEmpty) throw QuestionFormatException('answers が空です');
  return TextAnswerSpec(label: label, answers: answers);
}

TableCell _parseCell(Object? cell, Map<String, List<String>> choiceSets) {
  if (cell is String) return FixedCell(cell);
  final m = _map(cell);
  if (m.containsKey('answer')) {
    final choices = m.containsKey('choices')
        ? [for (final c in _list(m['choices'])) _str(c)]
        : choiceSets[m['choiceSetId']] ?? (throw QuestionFormatException('choiceSetId が見つかりません'));
    return SelectCell(answer: _str(m['answer']), choices: choices);
  }
  return EntryCell(_parseSpec(m));
}

List<dynamic> _list(Object? v) => v == null ? const [] : (v is List ? v : throw QuestionFormatException('配列ではありません'));
Map<String, dynamic> _map(Object? v) => v is Map ? v.cast<String, dynamic>() : throw QuestionFormatException('オブジェクトではありません');
String _str(Object? v) => v is String ? v : throw QuestionFormatException('文字列ではありません');
