import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/question_pack/prompt_builder.dart';

void main() {
  test('アプリの作問プロンプトは試験に使ったプロンプトと完全に一致する', () {
    // trials/prompts/*.txt は trials/build_prompts.py が GENERATE.md から組み立てたもの。
    const cases = {
      'A-boki': PromptRequest(exam: '簿記3級', scope: '仕訳の基本（現金・掛け取引・仕入・売上）', count: 5, level: '本番と同じくらい', types: ['single', 'table']),
      'B-itpass': PromptRequest(exam: 'ITパスポート', scope: 'テクノロジ系（ハードウェア・ネットワーク・セキュリティ）', count: 10, level: '本番と同じくらい', types: ['single', 'multiple', 'input']),
      'C-eiken': PromptRequest(exam: '英検3級', scope: '長文読解と語彙', count: 6, level: '本番と同じくらい', types: ['single', 'fill', 'order', 'passage']),
      'D-all': PromptRequest(exam: 'FP3級', scope: 'ライフプランと税金の基本', count: 8, level: '本番と同じくらい', types: ['single', 'multiple', 'input', 'table', 'order', 'group', 'fill']),
    };
    for (final e in cases.entries) {
      final want = File('design/question-engine/v0.2/trials/prompts/${e.key}.txt').readAsStringSync().replaceAll('\r\n', '\n');
      expect(buildGenerationPrompt(e.value), want, reason: '${e.key}: GENERATE.md を変えたら gen_prompt_templates.py と build_prompts.py を再実行');
    }
  });

  test('プロンプトに未記入の〈 〉が残らない', () {
    final p = buildGenerationPrompt(const PromptRequest(exam: 'X', scope: 'Y', count: 3, level: 'Z', types: ['single', 'fill', 'single', 'unknown']));
    expect(p, isNot(contains('〈')));
    expect(p, contains('- 使う形式：single、fill\n'));
    expect(p.indexOf('## single'), lessThan(p.indexOf('## fill')));
    expect('## single'.allMatches(p), hasLength(1));
  });

  test('不正な指定は拒否する', () {
    expect(() => buildGenerationPrompt(const PromptRequest(exam: 'X', scope: 'Y', count: 3, level: 'Z', types: ['passage'])), throwsArgumentError);
    expect(() => buildGenerationPrompt(const PromptRequest(exam: 'X', scope: 'Y', count: 0, level: 'Z', types: ['single'])), throwsArgumentError);
    expect(buildGenerationPrompt(const PromptRequest(exam: 'X', scope: 'Y', count: 30, level: 'Z', types: ['single'])), contains('- 問題数：30問'));
  });
}
