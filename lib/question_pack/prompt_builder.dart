import 'prompt_templates.dart';

/// 作問プロンプトで選べる形式（表示名つき）。passage は形式ではなく「共通の本文」。
const promptTypeLabels = <String, String>{
  'single': '1つ選ぶ（単一選択）',
  'multiple': 'すべて選ぶ（複数選択）',
  'input': '文字・数値を入力',
  'table': '表を埋める',
  'order': '並べ替え',
  'group': '分類',
  'fill': '語群から穴埋め',
  'passage': '共通の本文（長文読解・事例問題）',
};

class PromptRequest {
  const PromptRequest({required this.exam, required this.scope, required this.count, required this.level, required this.types});
  final String exam;
  final String scope;
  final int count;
  final String level;

  /// promptTypeLabels のキー。
  final List<String> types;
}

/// 作問プロンプトを組み立てる。prompts/GENERATE.md の【共通部分】に、選んだ形式の例だけを続ける。
String buildGenerationPrompt(PromptRequest r) {
  // 指定された順（画面では一覧の順）を保ち、重複と未知の名前は除く。
  final ordered = r.types.where(promptTypeLabels.containsKey).toSet().toList();
  final formats = ordered.where((t) => t != 'passage').toList();
  if (formats.isEmpty) throw ArgumentError('形式を1つ以上選んでください');
  if (r.count < 1) throw ArgumentError('問題数は1以上です');
  final typeText = formats.join('、') + (ordered.contains('passage') ? '（共通の本文も使う）' : '');
  final common = promptCommonTemplate
      .replaceAll('〈例：簿記3級〉', r.exam.trim())
      .replaceAll('〈例：仕訳の基本〉', r.scope.trim())
      .replaceAll('〈1〜10の数〉', '${r.count}')
      .replaceAll('〈例：本番と同じくらい〉', r.level.trim())
      .replaceAll('〈下にある形式の名前。例：single と table〉', typeText);
  return '$common\n\n${ordered.map((t) => promptTypeBlocks[t]!).join('\n\n')}';
}
