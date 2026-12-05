import 'dart:convert';
import 'dart:math' as math;

import 'normalize.dart';

/// 問題JSON v2 の取り込み検査。
/// 規則の正本：design/question-engine/v0.2/docs/IMPORT_VALIDATION.md
/// 参照実装：design/question-engine/v0.2/tools/validate_cpq.py（同じ例で結果が一致することをテストで確認）

const questionTypes = ['single', 'multiple', 'input', 'table', 'order', 'group', 'fill'];
const _topKeys = ['format', 'version', 'title', 'exam', 'questionCount', 'passages', 'choiceSets', 'questions'];
const _commonKeys = ['id', 'type', 'passageId', 'question', 'explanation'];
const _typeKeys = {
  'single': ['options'],
  'multiple': ['options'],
  'input': ['blanks'],
  'table': ['columns', 'rows'],
  'order': ['items'],
  'group': ['groups'],
  'fill': ['text', 'extraWords'],
};
final _idRe = RegExp(r'^[A-Za-z0-9_\-぀-ヿ一-鿿]{1,40}$');
final blankPattern = RegExp(r'\[\[(.*?)\]\]');
final _labelPrefixRe = RegExp(r'^\s*([①-⑳]|([ア-ンA-Za-z]|\d{1,2}|\([\p{L}\p{N}]\)|（[\p{L}\p{N}]）)\s*[\.．、:：)）])', unicode: true);
final _passageWords = RegExp(r'本文|上の文|次の文章|長文|according to the (passage|text|story|article)|in the (passage|text|story|article)', caseSensitive: false);
const _allOfAbove = ['上記のすべて', '上記すべて', '以上すべて', 'すべて正しい', 'どれも正しくない', '上記のいずれでもない', 'all of the above', 'none of the above'];

class ValidationIssue {
  const ValidationIssue(this.code, this.where, this.message);
  final String code;
  final String where;
  final String message;
  bool get isError => code.startsWith('E-');
  @override
  String toString() => '[$code] $where：$message';
}

class ValidationReport {
  final List<ValidationIssue> errors = [];
  final List<ValidationIssue> warnings = [];
  final List<String> fixes = [];
  bool truncated = false;

  /// 検査を通ったJSON（包み紙を除いた本体を解析したもの）。エラーがあれば null。
  Map<String, dynamic>? data;

  bool get ok => errors.isEmpty && data != null;

  void err(String code, String where, String msg) => errors.add(ValidationIssue(code, where, msg));
  void warn(String code, String where, String msg) => warnings.add(ValidationIssue(code, where, msg));

  /// 画面に出し、ユーザーがAIの会話に貼る修正依頼文。
  String fixPrompt() {
    if (truncated) {
      return 'あなたが作ったJSONは途中で切れていて、問題アプリに取り込めませんでした。出力の長さの上限に達したようです。\n'
          '同じ条件で、問題数を半分に減らして作り直してください。questionCount も実際の問題数に合わせてください。出力はJSONだけにしてください。';
    }
    final lines = <String>[
      'あなたが作ったJSONを問題アプリに取り込んだところ、次の誤りが見つかりました。',
      '誤りの箇所だけを直し、それ以外の内容は変えずに、JSON全体をもう一度出力してください。出力はJSONだけにしてください。',
      '',
      ...errors.map((e) => '- $e'),
    ];
    if (warnings.isNotEmpty) {
      lines
        ..add('')
        ..add('あわせて、次の点も直してください。')
        ..addAll(warnings.map((w) => '- $w'));
    }
    return lines.join('\n');
  }
}

/// 貼り付けられた文字列を検査する。
ValidationReport validateQuestionPackText(String raw) {
  final rep = ValidationReport();
  final data = _readJson(raw, rep);
  if (data != null) {
    _validate(data, rep);
    if (rep.errors.isEmpty && data is Map<String, dynamic>) rep.data = data;
  }
  return rep;
}

// ---------- 1. 読み取り（意味を変えない修正だけ自動で行う） ----------

int _jsonEnd(String s, int start) {
  var depth = 0;
  var inStr = false;
  var esc = false;
  for (var i = start; i < s.length; i++) {
    final c = s[i];
    if (inStr) {
      if (esc) {
        esc = false;
      } else if (c == r'\') {
        esc = true;
      } else if (c == '"') {
        inStr = false;
      }
    } else if (c == '"') {
      inStr = true;
    } else if (c == '{' || c == '[') {
      depth++;
    } else if (c == '}' || c == ']') {
      depth--;
      if (depth == 0) return i;
    }
  }
  return -1;
}

(String, int) _stripTrailingCommas(String s) {
  final out = StringBuffer();
  var inStr = false;
  var esc = false;
  var count = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (inStr) {
      out.write(c);
      if (esc) {
        esc = false;
      } else if (c == r'\') {
        esc = true;
      } else if (c == '"') {
        inStr = false;
      }
      continue;
    }
    if (c == '"') {
      inStr = true;
      out.write(c);
      continue;
    }
    if (c == ',') {
      var j = i + 1;
      while (j < s.length && ' \t\r\n'.contains(s[j])) {
        j++;
      }
      if (j < s.length && (s[j] == '}' || s[j] == ']')) {
        count++;
        continue;
      }
    }
    out.write(c);
  }
  return (out.toString(), count);
}

/// Markdown として画面に出た出力をコピーした時に付く、記号の前の \ を除く（例：`\[` → `[`）。
/// JSON では文字列の外の \ も、文字列の中の `\[` `\_` なども正しくないので、除いても意味は変わらない。
/// 文字列の中の正しいエスケープ（\" \\ \/ \b \f \n \r \t \u）と、文字の前の \ はそのまま残す。
const _markdownEscapable = r'[]{}()*_#+-.!|<>~`=:;,?@$%&^' "'";

(String, int) _stripMarkdownEscapes(String s) {
  final out = StringBuffer();
  var inStr = false;
  var count = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final next = i + 1 < s.length ? s[i + 1] : '';
    if (c == r'\') {
      if (_markdownEscapable.contains(next) && next.isNotEmpty) {
        count++;
        continue;
      }
      if (inStr) {
        out
          ..write(c)
          ..write(next);
        i++;
        continue;
      }
    } else if (c == '"') {
      inStr = !inStr;
    }
    out.write(c);
  }
  return (out.toString(), count);
}

Object? _readJson(String raw, ValidationReport rep) {
  var text = raw;
  if (text.startsWith('﻿')) {
    text = text.substring(1);
    rep.fixes.add('先頭のBOMを除きました');
  }
  final start = text.indexOf('{');
  if (start == -1) {
    rep.err('E-PARSE-00', '全体', 'JSONが見つかりません。AIの出力から { で始まるJSON部分をそのまま貼り付けてください');
    return null;
  }
  final end = _jsonEnd(text, start);
  if (end == -1) {
    rep.err('E-PARSE-02', '全体', 'JSONが途中で切れています（閉じ括弧が足りません）。AIの出力上限に達した可能性があります。問題数を減らして（10問以下）作り直してください');
    rep.truncated = true;
    return null;
  }
  if (text.substring(0, start).trim().isNotEmpty || text.substring(end + 1).trim().isNotEmpty) {
    rep.fixes.add('JSONの前後にあった説明文やコードブロック記号（```）を除きました');
  }
  final (unescaped, m) = _stripMarkdownEscapes(text.substring(start, end + 1));
  if (m > 0) rep.fixes.add('コピーの時に記号の前に付いた \\ を$mか所除きました');
  final (body, n) = _stripTrailingCommas(unescaped);
  if (n > 0) rep.fixes.add('不要な末尾カンマを$nか所除きました');
  try {
    return jsonDecode(body);
  } on FormatException catch (e) {
    final offset = (e.offset ?? 0).clamp(0, body.length);
    final before = body.substring(0, offset);
    final lineNo = '\n'.allMatches(before).length + 1;
    final col = offset - (before.lastIndexOf('\n') + 1) + 1;
    final lines = body.split('\n');
    final line = lineNo - 1 < lines.length ? lines[lineNo - 1] : '';
    var hint = '';
    if (RegExp('[“”„]').hasMatch(line)) {
      hint = '飾りの引用符（“ ”）が使われています。半角の " に直してください。';
    } else if (line.contains('//') || line.contains('/*')) {
      hint = 'JSONにはコメントを書けません。コメントを消してください。';
    }
    final shown = line.trim();
    rep.err('E-PARSE-01', '$lineNo行目$col文字目', 'JSONとして読めません（${e.message}）。$hint該当行：${shown.length > 80 ? shown.substring(0, 80) : shown}');
    return null;
  }
}

// ---------- 2. 構造と意味の検査 ----------

bool _isText(Object? v) => v is String && v.trim().isNotEmpty;
bool _isNumber(Object? v) => v is num;

double _similarity(String a, String b) {
  if (a.isEmpty && b.isEmpty) return 1;
  final dp = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      dp[i][j] = a[i - 1] == b[j - 1] ? dp[i - 1][j - 1] + 1 : math.max(dp[i - 1][j], dp[i][j - 1]);
    }
  }
  return 2 * dp[a.length][b.length] / (a.length + b.length);
}

String _suggest(String key, List<String> allowed) {
  String? best;
  var bestScore = 0.5;
  for (final k in allowed) {
    final s = _similarity(key, k);
    if (s >= bestScore) {
      bestScore = s;
      best = k;
    }
  }
  return best == null ? '' : '（「$best」の書き間違いではありませんか）';
}

void _checkKeys(Map obj, List<String> allowed, String where, ValidationReport rep) {
  for (final k in obj.keys) {
    if (!allowed.contains(k)) {
      rep.err('E-KEY-01', where, '使えないキー「$k」があります${_suggest('$k', allowed)}。使えるキー：${allowed.join(', ')}');
    }
  }
}

bool _needText(Map obj, String key, String where, ValidationReport rep) {
  if (!obj.containsKey(key)) {
    rep.err('E-REQ-01', where, '「$key」がありません');
    return false;
  }
  if (!_isText(obj[key])) {
    rep.err('E-TYPE-01', where, '「$key」は空でない文字列にしてください');
    return false;
  }
  return true;
}

bool _checkNumber(Object? v, String where, String key, ValidationReport rep) {
  if (_isNumber(v)) return true;
  if (v is String) {
    final parsed = parseNumberInput(v);
    if (parsed != null) {
      final cleaned = parsed == parsed.roundToDouble() ? parsed.round().toString() : parsed.toString();
      rep.err('E-TYPE-02', where, '「$key」が文字列 "$v" になっています。カンマや単位を付けず、引用符なしの数値 $cleaned で書いてください');
      return false;
    }
  }
  rep.err('E-TYPE-02', where, '「$key」は数値（引用符なし、カンマなし）で書いてください');
  return false;
}

List<String> _duplicates(List<String> values) {
  final normed = values.map(normalizeAnswer).toList();
  final dup = <String>{};
  for (var i = 0; i < values.length; i++) {
    if (normed.where((n) => n == normed[i]).length > 1) dup.add(values[i]);
  }
  return dup.toList()..sort();
}

List<String>? _checkTextsList(Object? v, String where, String key, ValidationReport rep, int minItems) {
  if (v is! List || !v.every(_isText)) {
    rep.err('E-TYPE-03', where, '「$key」は空でない文字列の配列にしてください');
    return null;
  }
  final list = v.cast<String>();
  if (list.length < minItems) rep.err('E-COUNT-01', where, '「$key」は$minItems個以上必要です（現在${list.length}個）');
  final dup = _duplicates(list);
  if (dup.isNotEmpty) rep.err('E-DUP-02', where, '「$key」に同じ内容が重複しています：${dup.join(', ')}');
  return list;
}

void _checkOptions(Map q, String where, ValidationReport rep, {required bool single}) {
  final opts = q['options'];
  if (opts is! List || opts.length < 2) {
    rep.err('E-COUNT-01', where, '「options」は選択肢を2個以上の配列にしてください');
    return;
  }
  final texts = <String>[];
  var nCorrect = 0;
  for (var i = 0; i < opts.length; i++) {
    final o = opts[i];
    final w = '$where options[$i]';
    if (o is! Map) {
      rep.err('E-TYPE-04', w, '選択肢は {"text": "...", "correct": true または false} の形にしてください');
      continue;
    }
    _checkKeys(o, ['text', 'correct'], w, rep);
    if (_needText(o, 'text', w, rep)) {
      final t = o['text'] as String;
      texts.add(t);
      if (_labelPrefixRe.hasMatch(t)) {
        rep.warn('W-LABEL-01', w, '選択肢の先頭に記号（「${t.length > 3 ? t.substring(0, 3) : t}」など）があります。アプリが記号を付けて並べ替えるので、記号は書かないでください');
      }
      final n = normalizeAnswer(t);
      if (_allOfAbove.any(n.contains)) {
        rep.warn('W-ALL-01', w, '「上記すべて」のような選択肢は、並べ替えると意味が崩れます。具体的な内容の選択肢にしてください');
      }
    }
    final c = o['correct'];
    if (c is! bool) {
      rep.err('E-TYPE-05', w, '「correct」は true か false（引用符なし）で書いてください');
    } else if (c) {
      nCorrect++;
    }
  }
  final dup = _duplicates(texts);
  if (dup.isNotEmpty) rep.err('E-DUP-02', where, '同じ内容の選択肢があります：${dup.join(', ')}');
  if (single && nCorrect != 1) {
    rep.err('E-ANS-01', where, '単一選択（single）は correct: true をちょうど1つにしてください（現在$nCorrect個）。正解が複数あるなら type を multiple にしてください');
  }
  if (!single) {
    if (nCorrect == 0) {
      rep.err('E-ANS-02', where, '複数選択（multiple）に correct: true が1つもありません');
    } else if (nCorrect == opts.length) {
      rep.warn('W-ANS-03', where, 'すべての選択肢が正解になっています。意図どおりか確認してください');
    } else if (nCorrect == 1) {
      rep.warn('W-ANS-04', where, '正解が1つだけです。1つだけ選ぶ問題なら type を single にしてください');
    }
  }
  final qtext = _isText(q['question']) ? normalizeAnswer(q['question'] as String) : '';
  for (final o in opts) {
    if (o is Map && o['correct'] == true && _isText(o['text'])) {
      final n = normalizeAnswer(o['text'] as String);
      if (n.length >= 4 && qtext.contains(n)) {
        rep.warn('W-LEAK-01', where, '正解の選択肢「${o['text']}」が問題文にそのまま含まれています');
      }
    }
  }
}

void _checkBlankObj(Object? b, String where, ValidationReport rep, {required bool allowLabel}) {
  if (b is! Map) {
    rep.err('E-TYPE-04', where, '空欄は {"answers": [...]} か {"number": 数値} の形にしてください');
    return;
  }
  final hasA = b.containsKey('answers');
  final hasN = b.containsKey('number');
  if (hasA && hasN) {
    rep.err('E-SHAPE-01', where, '「answers」と「number」は同時に書けません。文字で答えるなら answers、数値で答えるなら number だけにしてください');
    return;
  }
  if (!hasA && !hasN) {
    _checkKeys(b, [if (allowLabel) 'label', 'answers', 'number', 'tolerance', 'unit'], where, rep);
    rep.err('E-REQ-01', where, '正解がありません。文字で答えるなら「answers」（配列）、数値で答えるなら「number」を書いてください');
    return;
  }
  if (hasA) {
    _checkKeys(b, [if (allowLabel) 'label', 'answers'], where, rep);
    _checkTextsList(b['answers'], where, 'answers', rep, 1);
  } else {
    _checkKeys(b, [if (allowLabel) ...['label', 'unit'], 'number', 'tolerance'], where, rep);
    _checkNumber(b['number'], where, 'number', rep);
    if (b.containsKey('tolerance') && _checkNumber(b['tolerance'], where, 'tolerance', rep) && (b['tolerance'] as num) < 0) {
      rep.err('E-RANGE-01', where, '「tolerance」は0以上にしてください');
    }
  }
  for (final k in ['label', 'unit']) {
    if (b.containsKey(k) && !_isText(b[k])) rep.err('E-TYPE-01', where, '「$k」は空でない文字列にしてください');
  }
}

void _checkInput(Map q, String where, ValidationReport rep) {
  final blanks = q['blanks'];
  if (blanks is! List || blanks.isEmpty) {
    rep.err('E-REQ-01', where, '「blanks」（空欄の配列）が1個以上必要です');
    return;
  }
  for (var i = 0; i < blanks.length; i++) {
    final b = blanks[i];
    _checkBlankObj(b, '$where blanks[$i]', rep, allowLabel: true);
    if (b is Map && blanks.length > 1 && !b.containsKey('label')) {
      rep.warn('W-LABEL-02', '$where blanks[$i]', '空欄が複数あるときは、どの空欄か分かるように「label」を付けてください');
    }
  }
  final qtext = _isText(q['question']) ? normalizeAnswer(q['question'] as String) : '';
  for (var i = 0; i < blanks.length; i++) {
    final b = blanks[i];
    if (b is Map && b['answers'] is List) {
      for (final a in b['answers'] as List) {
        if (_isText(a)) {
          final n = normalizeAnswer(a as String);
          if (n.length >= 2 && qtext.contains(n)) rep.warn('W-LEAK-01', '$where blanks[$i]', '正解「$a」が問題文にそのまま含まれています');
        }
      }
    }
  }
}

void _checkTable(Map q, String where, ValidationReport rep, Map<String, List<String>> choiceSets) {
  final cols = q['columns'];
  if (cols is! List || cols.isEmpty || !cols.every(_isText)) {
    rep.err('E-TYPE-03', where, '「columns」は見出しの文字列の配列にしてください');
    return;
  }
  final rows = q['rows'];
  if (rows is! List || rows.isEmpty) {
    rep.err('E-REQ-01', where, '「rows」（行の配列）が1行以上必要です');
    return;
  }
  var nInput = 0;
  for (var r = 0; r < rows.length; r++) {
    final row = rows[r];
    final wr = '$where rows[$r]';
    if (row is! List) {
      rep.err('E-TYPE-03', wr, '各行はセルの配列にしてください');
      continue;
    }
    if (row.length != cols.length) rep.err('E-SHAPE-02', wr, 'セルの数（${row.length}）が見出しの数（${cols.length}）と合いません');
    for (var c = 0; c < row.length; c++) {
      final cell = row[c];
      final wc = '$wr[$c]';
      if (cell is String) continue;
      if (_isNumber(cell)) {
        final v = formatPlainNumber(cell as num);
        rep.err('E-TYPE-06', wc, '固定セルに数値 $v がそのまま書かれています。表示するだけなら文字列 "$v" に、答えさせるなら {"number": $v} にしてください');
        continue;
      }
      if (cell is! Map) {
        rep.err('E-TYPE-04', wc, 'セルは文字列（表示のみ）か、答えさせるセルのオブジェクトにしてください');
        continue;
      }
      nInput++;
      if (cell.containsKey('answer') || cell.containsKey('choices') || cell.containsKey('choiceSetId')) {
        _checkKeys(cell, ['answer', 'choices', 'choiceSetId'], wc, rep);
        if (!_needText(cell, 'answer', wc, rep)) continue;
        final hasC = cell.containsKey('choices');
        final hasS = cell.containsKey('choiceSetId');
        if (hasC == hasS) {
          rep.err('E-SHAPE-03', wc, '選択セルは「choices」（選択肢の配列）か「choiceSetId」（共通の選択肢リストのID）のどちらか一方を書いてください');
          continue;
        }
        List<String> pool;
        if (hasC) {
          pool = _checkTextsList(cell['choices'], wc, 'choices', rep, 2) ?? const [];
        } else {
          final sid = cell['choiceSetId'];
          if (sid is! String || !choiceSets.containsKey(sid)) {
            rep.err('E-REF-02', wc, 'choiceSetId「$sid」に当たる choiceSets がありません。存在するID：${choiceSets.isEmpty ? 'なし' : choiceSets.keys.join(', ')}');
            continue;
          }
          pool = choiceSets[sid]!;
        }
        final answer = normalizeAnswer(cell['answer'] as String);
        if (!pool.map(normalizeAnswer).contains(answer)) {
          rep.err('E-ANS-05', wc, '正解「${cell['answer']}」が選択肢の中にありません。選択肢の文字と完全に同じにしてください');
        }
      } else {
        _checkBlankObj(cell, wc, rep, allowLabel: false);
      }
    }
  }
  if (nInput == 0) rep.err('E-COUNT-02', where, '答えさせるセルが1つもありません');
}

/// エラー文に出す数値（JSONに書かれたままの表記）。
String formatPlainNumber(num v) => '$v';

void _checkOrder(Map q, String where, ValidationReport rep) {
  if (!q.containsKey('items')) {
    rep.err('E-REQ-01', where, '「items」（正しい順に並べた項目の配列）がありません');
    return;
  }
  _checkTextsList(q['items'], where, 'items', rep, 2);
}

void _checkGroup(Map q, String where, ValidationReport rep) {
  final groups = q['groups'];
  if (groups is! List || groups.length < 2) {
    rep.err('E-COUNT-01', where, '「groups」はグループを2個以上の配列にしてください');
    return;
  }
  final allItems = <String>[];
  final names = <String>[];
  for (var i = 0; i < groups.length; i++) {
    final g = groups[i];
    final w = '$where groups[$i]';
    if (g is! Map) {
      rep.err('E-TYPE-04', w, 'グループは {"name": "...", "items": [...]} の形にしてください');
      continue;
    }
    _checkKeys(g, ['name', 'items'], w, rep);
    if (_needText(g, 'name', w, rep)) names.add(g['name'] as String);
    final items = g['items'];
    if (items is! List || items.isEmpty || !items.every(_isText)) {
      rep.err('E-TYPE-03', w, '「items」は1個以上の文字列の配列にしてください');
      continue;
    }
    allItems.addAll(items.cast<String>());
  }
  final dup = _duplicates(allItems);
  if (dup.isNotEmpty) {
    rep.err('E-DUP-02', where, '同じ項目が複数のグループ（または同じグループ内）にあります：${dup.join(', ')}。1つの項目は1つのグループにだけ入れてください');
  }
  if (_duplicates(names).isNotEmpty) rep.err('E-DUP-02', where, 'グループ名が重複しています');
}

void _checkFill(Map q, String where, ValidationReport rep) {
  if (!_needText(q, 'text', where, rep)) return;
  final text = q['text'] as String;
  final blanks = blankPattern.allMatches(text).map((m) => m.group(1)!).toList();
  if (blanks.isEmpty) {
    rep.err('E-SHAPE-04', where, '「text」に空欄がありません。正解の語を [[ ]] で囲んで書いてください（例：日本の首都は[[東京]]です。）');
    return;
  }
  if (blanks.any((b) => b.trim().isEmpty)) rep.err('E-SHAPE-04', where, '中身が空の [[ ]] があります。[[ ]] の中には正解の語を書いてください');
  final rest = text.replaceAll(blankPattern, '');
  if (rest.contains('[[') || rest.contains(']]')) rep.err('E-SHAPE-04', where, '[[ と ]] の対応が崩れています');
  final normRest = normalizeAnswer(rest);
  final leaked = blanks.where((b) => normalizeAnswer(b).length >= 2 && normRest.contains(normalizeAnswer(b))).toSet().toList()..sort();
  if (leaked.isNotEmpty) {
    rep.warn('W-LEAK-02', where, '空欄の正解「${leaked.join('」「')}」が、空欄以外の場所にも書かれていて答えが見えます。別の言い方に変えてください');
  }
  final extra = q['extraWords'];
  if (q.containsKey('extraWords')) {
    if (extra is! List || !extra.every(_isText)) {
      rep.err('E-TYPE-03', where, '「extraWords」は文字列の配列にしてください');
      return;
    }
    final nb = blanks.map(normalizeAnswer).toSet();
    final clash = extra.cast<String>().where((x) => nb.contains(normalizeAnswer(x))).toList();
    if (clash.isNotEmpty) {
      rep.err('E-ANS-06', where, 'extraWords（誤りの語）に正解の語と同じものがあります：${clash.join(', ')}。どちらの空欄にも入り得るので、採点があいまいになります');
    }
  }
  if (!q.containsKey('extraWords') || (extra as List).isEmpty) {
    if (blanks.map(normalizeAnswer).toSet().length < 2) {
      rep.warn('W-FILL-01', where, '語群が1語しかありません。extraWords に誤りの語を加えると問題になります');
    }
  }
}

void _validate(Object? data, ValidationReport rep) {
  if (data is! Map) {
    rep.err('E-TYPE-04', '全体', 'JSONの一番外側は { } のオブジェクトにしてください');
    return;
  }
  _checkKeys(data, _topKeys, '全体', rep);
  if (data['format'] != 'checkpoint-question-pack') rep.err('E-FMT-01', '全体', '「format」は "checkpoint-question-pack" にしてください');
  final version = data['version'];
  if (!(version is num && version == 2)) rep.err('E-FMT-02', '全体', '「version」は数値の 2 にしてください');
  _needText(data, 'title', '全体', rep);
  _needText(data, 'exam', '全体', rep);

  final passages = <String>{};
  if (data.containsKey('passages')) {
    final ps = data['passages'];
    if (ps is! List || ps.isEmpty) {
      rep.err('E-TYPE-03', 'passages', '「passages」は本文の配列にしてください（使わないならキーごと消してください）');
    } else {
      for (var i = 0; i < ps.length; i++) {
        final p = ps[i];
        final w = 'passages[$i]';
        if (p is! Map) {
          rep.err('E-TYPE-04', w, '本文は {"id": "...", "text": "..."} の形にしてください');
          continue;
        }
        _checkKeys(p, ['id', 'text'], w, rep);
        _needText(p, 'text', w, rep);
        final pid = p['id'];
        if (pid is! String || !_idRe.hasMatch(pid)) {
          rep.err('E-ID-01', w, '「id」は英数字の短い文字列にしてください（例：P1）');
        } else if (passages.contains(pid)) {
          rep.err('E-DUP-01', w, '本文のID「$pid」が重複しています');
        } else {
          passages.add(pid);
        }
      }
    }
  }

  final choiceSets = <String, List<String>>{};
  if (data.containsKey('choiceSets')) {
    final cs = data['choiceSets'];
    if (cs is! List || cs.isEmpty) {
      rep.err('E-TYPE-03', 'choiceSets', '「choiceSets」は選択肢リストの配列にしてください（使わないならキーごと消してください）');
    } else {
      for (var i = 0; i < cs.length; i++) {
        final s = cs[i];
        final w = 'choiceSets[$i]';
        if (s is! Map) {
          rep.err('E-TYPE-04', w, '選択肢リストは {"id": "...", "choices": [...]} の形にしてください');
          continue;
        }
        _checkKeys(s, ['id', 'choices'], w, rep);
        final sid = s['id'];
        final lst = _checkTextsList(s['choices'], w, 'choices', rep, 2);
        if (sid is! String || !_idRe.hasMatch(sid)) {
          rep.err('E-ID-01', w, '「id」は短い文字列にしてください（例：勘定科目）');
        } else if (choiceSets.containsKey(sid)) {
          rep.err('E-DUP-01', w, '選択肢リストのID「$sid」が重複しています');
        } else if (lst != null) {
          choiceSets[sid] = lst;
        }
      }
    }
  }

  final qs = data['questions'];
  if (qs is! List || qs.isEmpty) {
    rep.err('E-REQ-01', '全体', '「questions」（問題の配列）が1問以上必要です');
    return;
  }
  final qc = data['questionCount'];
  if (qc is! int) {
    rep.err('E-REQ-02', '全体', '「questionCount」に問題の数を数値で書いてください');
  } else if (qc != qs.length) {
    rep.err('E-COUNT-03', '全体', 'questionCount は $qc ですが、実際の問題は ${qs.length} 問です。問題を省略せずにすべて書いてください（途中で切れた場合は問題数を減らして作り直してください）');
  }

  final seenIds = <String>{};
  final usedPassages = <String>{};
  final usedSets = <String>{};
  final allTypeKeys = (_typeKeys.values.expand((v) => v).toSet().toList()..sort());
  for (var i = 0; i < qs.length; i++) {
    final q = qs[i];
    final qid = q is Map ? q['id'] : null;
    final where = 'questions[$i]${qid is String ? '（id: $qid）' : ''}';
    if (q is! Map) {
      rep.err('E-TYPE-04', where, '問題は { } のオブジェクトにしてください');
      continue;
    }
    if (qid is! String || !_idRe.hasMatch(qid)) {
      rep.err('E-ID-01', where, '「id」は英数字の短い文字列にしてください（例：q1）');
    } else if (seenIds.contains(qid)) {
      rep.err('E-DUP-01', where, '問題ID「$qid」が重複しています。すべて別のIDにしてください');
    } else {
      seenIds.add(qid);
    }
    final t = q['type'];
    if (t is! String || !questionTypes.contains(t)) {
      rep.err('E-TYPE-07', where, '「type」が「$t」になっています。${questionTypes.join(', ')} のどれかにしてください${_suggest('$t', questionTypes)}');
      _checkKeys(q, [..._commonKeys, ...allTypeKeys], where, rep);
      continue;
    }
    _checkKeys(q, [..._commonKeys, ..._typeKeys[t]!], where, rep);
    _needText(q, 'question', where, rep);
    _needText(q, 'explanation', where, rep);
    if (q.containsKey('passageId')) {
      final pid = q['passageId'];
      if (!passages.contains(pid)) {
        rep.err('E-REF-01', where, 'passageId「$pid」に当たる本文が passages にありません（存在するID：${passages.isEmpty ? 'なし' : (passages.toList()..sort()).join(', ')}）。passages に id「$pid」の本文を追加してください。passageId を消すと、本文を読む問題が成り立たなくなります');
      } else {
        usedPassages.add(pid as String);
      }
    } else if (_isText(q['question']) && _passageWords.hasMatch(q['question'] as String)) {
      rep.warn('W-REF-03', where, '問題文が本文を参照していますが、passageId がありません。本文を passages に書き、passageId で指してください');
    }
    switch (t) {
      case 'single':
        _checkOptions(q, where, rep, single: true);
      case 'multiple':
        _checkOptions(q, where, rep, single: false);
      case 'input':
        _checkInput(q, where, rep);
      case 'table':
        _checkTable(q, where, rep, choiceSets);
        final rows = q['rows'];
        if (rows is List) {
          for (final row in rows) {
            if (row is List) {
              for (final cell in row) {
                if (cell is Map && cell['choiceSetId'] is String) usedSets.add(cell['choiceSetId'] as String);
              }
            }
          }
        }
      case 'order':
        _checkOrder(q, where, rep);
      case 'group':
        _checkGroup(q, where, rep);
      case 'fill':
        _checkFill(q, where, rep);
    }
  }
  for (final pid in (passages.difference(usedPassages).toList()..sort())) {
    rep.warn('W-UNUSED-01', 'passages', '本文「$pid」はどの問題からも使われていません');
  }
  for (final sid in (choiceSets.keys.toSet().difference(usedSets).toList()..sort())) {
    rep.warn('W-UNUSED-02', 'choiceSets', '選択肢リスト「$sid」はどのセルからも使われていません');
  }
}
