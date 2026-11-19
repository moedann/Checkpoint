import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/question_pack/validator.dart';

const _v02 = 'design/question-engine/v0.2';

void main() {
  final expected = (jsonDecode(File('$_v02/tools/expected_codes.json').readAsStringSync()) as Map).cast<String, dynamic>();

  group('Python参照実装と同じ結果になる', () {
    for (final entry in expected.entries) {
      test(entry.key, () {
        final report = validateQuestionPackText(File('$_v02/${entry.key}').readAsStringSync());
        final want = entry.value as Map;
        expect(report.errors.map((e) => e.code).toList(), want['errors'], reason: report.errors.join('\n'));
        expect(report.warnings.map((e) => e.code).toList(), want['warnings'], reason: report.warnings.join('\n'));
        expect(report.fixes.length, want['fixes']);
        expect(report.truncated, want['truncated']);
        expect(report.ok, (want['errors'] as List).isEmpty);
      });
    }
  });

  test('期待値ファイルが例と試験出力のすべてを含む', () {
    final files = [
      for (final dir in ['examples', 'trials/outputs'])
        ...Directory('$_v02/$dir').listSync(recursive: true).whereType<File>().map((f) => f.path.replaceAll(r'\', '/').substring('$_v02/'.length)),
    ]..sort();
    expect(expected.keys.toList()..sort(), files, reason: 'tools/export_expected_codes.py を再実行してください');
  });

  test('包み紙を除いて取り込み、自動修正を報告する', () {
    final r = validateQuestionPackText('はい！\n```json\n${_minimal()}\n```\nどうぞ');
    expect(r.ok, isTrue);
    expect(r.fixes, ['JSONの前後にあった説明文やコードブロック記号（```）を除きました']);
    expect(r.data!['title'], '最小');
  });

  test('コピーで記号の前に付いた \\ を除き、正しいエスケープは残す（2026-11-20 の取り込み失敗）', () {
    final r = validateQuestionPackText(File('$_v02/examples/broken/09-markdown-escaped.txt').readAsStringSync());
    expect(r.ok, isTrue, reason: r.errors.join('\n'));
    expect(r.fixes, ['コピーの時に記号の前に付いた \\ を14か所除きました']);
    final qs = r.data!['questions'] as List;
    expect(r.data!['title'], r'コピーで付いた \ の例');
    expect(qs[0]['explanation'], contains('"デフォルトゲートウェイ"は'));
    expect(qs[0]['explanation'], contains('\n改行も残す'));
    expect(qs[1]['text'], '受信者の[[公開鍵]]で暗号化し、受信者は自分の[[秘密鍵]]で復号する。');
  });

  test('文字の前の \\ は直さずに読めないと伝える', () {
    final r = validateQuestionPackText(_minimal().replaceFirst('"問"', r'"C:\Users"'));
    expect(r.errors.map((e) => e.code), ['E-PARSE-01']);
    expect(r.fixes, isEmpty);
  });

  test('文字列の中のカンマや括弧は修正の対象にしない', () {
    final r = validateQuestionPackText(_minimal(question: 'a,]b,}c {x}'));
    expect(r.ok, isTrue);
    expect(r.fixes, isEmpty);
  });

  test('途中切れの修正依頼文は作り直しを求める', () {
    final r = validateQuestionPackText('{"format": "checkpoint-question-pack", "questions": [');
    expect(r.truncated, isTrue);
    expect(r.fixPrompt(), contains('問題数を半分'));
  });

  test('修正依頼文にエラーと警告が入る', () {
    final r = validateQuestionPackText(File('$_v02/examples/broken/04-semantic-errors.json').readAsStringSync());
    final prompt = r.fixPrompt();
    expect(prompt, contains('[E-ANS-01] questions[0]（id: q1）'));
    expect(prompt, contains('あわせて、次の点も直してください。'));
    expect(prompt, contains('[W-ALL-01]'));
  });

  test('数値の文字列には直した値を示す', () {
    final r = validateQuestionPackText(_minimal(blank: '{"number": "１２０,０００"}'));
    expect(r.errors.single.code, 'E-TYPE-02');
    expect(r.errors.single.message, contains('引用符なしの数値 120000'));
  });
}

String _minimal({String question = '問', String blank = '{"answers": ["a"]}'}) => jsonEncode({
      'format': 'checkpoint-question-pack',
      'version': 2,
      'title': '最小',
      'exam': 'テスト',
      'questionCount': 1,
      'questions': [
        {'id': 'q1', 'type': 'input', 'question': question, 'explanation': '解説', 'blanks': [jsonDecode(blank)]},
      ],
    });
