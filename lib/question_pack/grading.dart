import 'model.dart';
import 'normalize.dart';

/// 回答と採点。表示（player.dart）とは分け、ゲートと練習で共通に使う。

enum Outcome { correct, partial, incorrect }

extension OutcomeLabel on Outcome {
  String get label => switch (this) {
        Outcome.correct => '正解',
        Outcome.partial => '一部正解',
        Outcome.incorrect => '不正解',
      };
  String get wire => name;
}

sealed class QuestionResponse {
  const QuestionResponse();
}

/// 選んだ選択肢（元の options の位置）。
class ChoiceResponse extends QuestionResponse {
  const ChoiceResponse(this.selected);
  final Set<int> selected;
}

/// 空欄ごとの入力。
class EntryResponse extends QuestionResponse {
  const EntryResponse(this.values);
  final List<String> values;
}

/// 表の入力セルごとの値（[TableQuestion.entryPositions] の順）。選択セルは選んだ文字。
class TableResponse extends QuestionResponse {
  const TableResponse(this.values);
  final List<String> values;
}

/// 並べた順（元の items の位置の並び）。
class OrderResponse extends QuestionResponse {
  const OrderResponse(this.order);
  final List<int> order;
}

/// 項目ごとに選んだグループ（[groupItems] の順）。
class GroupResponse extends QuestionResponse {
  const GroupResponse(this.assignment);
  final List<int?> assignment;
}

/// 空欄ごとに選んだ語（[FillQuestion.wordPool] の位置）。
class FillResponse extends QuestionResponse {
  const FillResponse(this.tokens);
  final List<int?> tokens;
}

class QuestionResult {
  const QuestionResult(this.outcome, this.parts);
  final Outcome outcome;

  /// 部分ごとの正誤。意味は形式による（選択肢・空欄・セル・位置・項目）。
  final List<bool> parts;
}

/// 分類問題の項目を平らにした一覧（テキスト, 正しいグループの位置）。
List<(String, int)> groupItems(GroupQuestion q) => [
      for (var g = 0; g < q.groups.length; g++)
        for (final item in q.groups[g].items) (item, g),
    ];

bool _specMatches(AnswerSpec spec, String input) => switch (spec) {
      TextAnswerSpec(:final answers) => answers.map(normalizeAnswer).contains(normalizeAnswer(input)),
      NumberAnswerSpec(:final number, :final tolerance) => () {
          final v = parseNumberInput(input);
          return v != null && numberMatches(v, number, tolerance);
        }(),
    };

bool _cellMatches(TableCell cell, String input) => switch (cell) {
      FixedCell() => true,
      EntryCell(:final spec) => _specMatches(spec, input),
      SelectCell(:final answer) => normalizeAnswer(answer) == normalizeAnswer(input),
    };

Outcome _fromParts(List<bool> parts) {
  if (parts.isNotEmpty && parts.every((p) => p)) return Outcome.correct;
  if (parts.any((p) => p)) return Outcome.partial;
  return Outcome.incorrect;
}

/// 提出できる状態か（未回答がないか）。
bool isResponseComplete(PackQuestion q, QuestionResponse? r) {
  if (r == null) return q is OrderQuestion;
  return switch ((q, r)) {
    (ChoiceQuestion(), ChoiceResponse(:final selected)) => selected.isNotEmpty,
    (InputQuestion(:final blanks), EntryResponse(:final values)) => values.length == blanks.length && values.every((v) => v.trim().isNotEmpty),
    (TableQuestion(), TableResponse(:final values)) => values.length == (q as TableQuestion).entryPositions.length && values.every((v) => v.trim().isNotEmpty),
    (OrderQuestion(:final items), OrderResponse(:final order)) => order.length == items.length,
    (GroupQuestion(), GroupResponse(:final assignment)) => assignment.length == groupItems(q as GroupQuestion).length && assignment.every((a) => a != null),
    (FillQuestion(:final blanks), FillResponse(:final tokens)) => tokens.length == blanks.length && tokens.every((t) => t != null),
    _ => false,
  };
}

/// 採点する。提出前に [isResponseComplete] で確認しておく。
QuestionResult gradeQuestion(PackQuestion q, QuestionResponse r) {
  switch ((q, r)) {
    case (ChoiceQuestion(:final options, :final multiple), ChoiceResponse(:final selected)):
      final parts = [for (var i = 0; i < options.length; i++) options[i].correct == selected.contains(i)];
      if (!multiple) {
        final ok = selected.length == 1 && options[selected.first].correct;
        return QuestionResult(ok ? Outcome.correct : Outcome.incorrect, parts);
      }
      if (parts.every((p) => p)) return QuestionResult(Outcome.correct, parts);
      final hitCorrect = [for (var i = 0; i < options.length; i++) if (options[i].correct && selected.contains(i)) i].isNotEmpty;
      return QuestionResult(hitCorrect ? Outcome.partial : Outcome.incorrect, parts);
    case (InputQuestion(:final blanks), EntryResponse(:final values)):
      final parts = [for (var i = 0; i < blanks.length; i++) i < values.length && _specMatches(blanks[i], values[i])];
      return QuestionResult(_fromParts(parts), parts);
    case (TableQuestion(), TableResponse(:final values)):
      final t = q as TableQuestion;
      final pos = t.entryPositions;
      final parts = [for (var i = 0; i < pos.length; i++) i < values.length && _cellMatches(t.rows[pos[i].$1][pos[i].$2], values[i])];
      return QuestionResult(_fromParts(parts), parts);
    case (OrderQuestion(:final items), OrderResponse(:final order)):
      // 同じ文字の項目はない（検査済み）ので、位置の一致で判定する。
      final parts = [for (var i = 0; i < items.length; i++) i < order.length && order[i] == i];
      return QuestionResult(parts.every((p) => p) ? Outcome.correct : (parts.any((p) => p) ? Outcome.partial : Outcome.incorrect), parts);
    case (GroupQuestion(), GroupResponse(:final assignment)):
      final items = groupItems(q as GroupQuestion);
      final parts = [for (var i = 0; i < items.length; i++) i < assignment.length && assignment[i] == items[i].$2];
      return QuestionResult(_fromParts(parts), parts);
    case (FillQuestion(:final blanks, :final wordPool), FillResponse(:final tokens)):
      final parts = [
        for (var i = 0; i < blanks.length; i++)
          i < tokens.length && tokens[i] != null && normalizeAnswer(wordPool[tokens[i]!]) == normalizeAnswer(blanks[i]),
      ];
      return QuestionResult(_fromParts(parts), parts);
    default:
      throw ArgumentError('回答の形式が問題の形式と合いません: ${q.type}');
  }
}

/// 正解の表示用の文字列。
String correctAnswerText(AnswerSpec spec) => switch (spec) {
      TextAnswerSpec(:final answers) => answers.join(' / '),
      NumberAnswerSpec(:final number, :final tolerance, :final unit) =>
        '${formatNumber(number)}${unit ?? ''}${tolerance > 0 ? '（±${formatNumber(tolerance)}）' : ''}',
    };
