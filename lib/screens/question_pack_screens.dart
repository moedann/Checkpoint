import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge.dart';
import '../question_pack/grading.dart';
import '../question_pack/model.dart';
import '../question_pack/player.dart';
import '../question_pack/prompt_builder.dart';
import '../question_pack/validator.dart';
import '../theme/app_theme.dart';
import 'format_demos.dart';

/// AIで作る問題集（JSON v2）の画面：作問プロンプト、取り込み、プレビュー、詳細、練習。

const typeNames = <String, String>{
  'single': '1つ選ぶ',
  'multiple': 'すべて選ぶ',
  'input': '入力',
  'table': '表',
  'order': '並べ替え',
  'group': '分類',
  'fill': '穴埋め',
};

Future<void> _copy(BuildContext context, String text, String message) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Widget _sectionLabel(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );

// ---------------- 作問プロンプト（段階式） ----------------

const _promptSteps = ['試験', '形式', '問題数', 'コピー'];

/// 形式カードの説明（例題アニメーションと一緒に出す）。
const _typeDescriptions = <String, String>{
  'single': '選択肢から正解を1つ選ぶ',
  'multiple': '当てはまるものをすべて選ぶ',
  'input': '答えの語句や数値を入力する',
  'table': '表の空欄を入力・選択で埋める（仕訳など）',
  'order': '項目を正しい順に並べ替える',
  'group': '項目をグループに分ける',
  'fill': '文中の空欄に語群から選んで入れる',
  'passage': '1つの本文に問題を複数つける（他の形式と組み合わせる）',
};

class QuestionPackPromptScreen extends StatefulWidget {
  const QuestionPackPromptScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;
  @override
  State<QuestionPackPromptScreen> createState() => _QuestionPackPromptScreenState();
}

class _QuestionPackPromptScreenState extends State<QuestionPackPromptScreen> with SingleTickerProviderStateMixin {
  final _exam = TextEditingController();
  final _scope = TextEditingController();
  final _level = TextEditingController(text: '本番と同じくらい');
  late final AnimationController _demo = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();
  final _countText = TextEditingController(text: '5');
  int? get _count { final n = int.tryParse(_countText.text.trim()); return n != null && n >= 1 ? n : null; }
  final _types = <String>{'single'};
  var _step = 0;

  @override
  void dispose() {
    _demo.dispose();
    _exam.dispose();
    _scope.dispose();
    _level.dispose();
    _countText.dispose();
    super.dispose();
  }

  /// その段階を終えられない理由。終えられるなら null。
  String? _problemAt(int step) => switch (step) {
        0 when _exam.text.trim().isEmpty => '試験の名前を入れてください',
        0 when _scope.text.trim().isEmpty => '範囲を入れてください',
        1 when _types.where((t) => t != 'passage').isEmpty => '形式を1つ以上選んでください（「共通の本文」だけでは作れません）',
        2 when _count == null => '問題数を1以上の数で入れてください',
        _ => null,
      };

  /// その段階まで進めるか（前の段階がすべて終わっているか）。
  bool _reachable(int step) => [for (var i = 0; i < step; i++) _problemAt(i)].every((p) => p == null);

  void _go(int step) {
    if (!_reachable(step)) return;
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
  }

  String get _levelText => _level.text.trim().isEmpty ? '本番と同じくらい' : _level.text.trim();

  String _prompt() => buildGenerationPrompt(PromptRequest(
        exam: _exam.text,
        scope: _scope.text,
        count: _count!,
        level: _levelText,
        types: [for (final t in promptTypeLabels.keys) if (_types.contains(t)) t],
      ));

  @override
  Widget build(BuildContext context) {
    final problem = _problemAt(_step);
    final last = _step == _promptSteps.length - 1;
    return Scaffold(
      appBar: AppBar(title: const Text('AIで問題集を作る')),
      body: Column(children: [
        _Breadcrumb(current: _step, reachable: _reachable, onTap: _go),
        const Divider(),
        Expanded(
          child: ListView(
            key: ValueKey(_step),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: switch (_step) {
              0 => _examStep(context),
              1 => _typeStep(context),
              2 => _countStep(context),
              _ => _copyStep(context),
            },
          ),
        ),
        if (!last)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (problem != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(problem, style: const TextStyle(color: checkpointOrange, fontSize: 13))),
                Row(children: [
                  if (_step > 0) ...[
                    Expanded(child: OutlinedButton(onPressed: () => _go(_step - 1), child: const Text('戻る'))),
                    const SizedBox(width: 12),
                  ],
                  Expanded(flex: 2, child: FilledButton(onPressed: problem == null ? () => _go(_step + 1) : null, child: const Text('次へ'))),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }

  List<Widget> _examStep(BuildContext context) => [
        Text('どの試験の、どの範囲の問題を作りますか？', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('あなたが使っているAI（ChatGPT・Gemini・Claudeなど）に貼るプロンプトを作ります。', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        TextField(controller: _exam, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: '試験', hintText: '例：簿記3級'), onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        TextField(controller: _scope, decoration: const InputDecoration(labelText: '範囲', hintText: '例：仕訳の基本'), onChanged: (_) => setState(() {})),
      ];

  List<Widget> _typeStep(BuildContext context) => [
        Text('どの形式で出題しますか？', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('いくつでも選べます。動きを見て、試験に近い形式を選んでください。', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        for (final e in promptTypeLabels.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FormatCard(
              label: e.value,
              description: _typeDescriptions[e.key]!,
              selected: _types.contains(e.key),
              demo: FormatDemo(type: e.key, animation: _demo),
              onTap: () => setState(() => _types.contains(e.key) ? _types.remove(e.key) : _types.add(e.key)),
            ),
          ),
      ];

  List<Widget> _countStep(BuildContext context) => [
        Text('何問、どのくらいの難しさで作りますか？', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        TextField(
          controller: _countText,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: '問題数', suffixText: '問'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        if ((_count ?? 0) > 10)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: checkpointSoftGreen, borderRadius: BorderRadius.circular(8), border: Border.all(color: checkpointOrange)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_rounded, color: checkpointOrange, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('10問を超えると、AIの出力が途中で切れて取り込めないことがあります。切れた場合は問題数を減らして作り直してください。', style: TextStyle(fontSize: 13))),
            ]),
          )
        else
          Text('おすすめは10問までです。AIの出力が途中で切れるのを防ぐためです。', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        TextField(controller: _level, decoration: const InputDecoration(labelText: '難しさ', hintText: '例：本番と同じくらい')),
      ];

  List<Widget> _copyStep(BuildContext context) => [
        Text('プロンプトをコピーして、AIに貼り付けてください', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: checkpointBorder)),
          child: Text(
            '${_exam.text.trim()}／${_scope.text.trim()}\n'
            '${[for (final t in promptTypeLabels.keys) if (_types.contains(t)) promptTypeLabels[t]!].join('、')}\n'
            '$_count問・$_levelText',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _copy(context, _prompt(), 'プロンプトをコピーしました。AIに貼り付けてください'),
          icon: const Icon(Icons.copy_rounded),
          label: const Text('プロンプトをコピー'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => QuestionPackImportScreen(bridge: widget.bridge))),
          icon: const Icon(Icons.download_rounded),
          label: const Text('AIの出力を取り込む'),
        ),
        _sectionLabel(context, 'この後の手順'),
        for (final step in const [
          '1. 自分のAIのチャットに貼り付けて送る',
          '2. AIが出したJSONを全部コピーする（前後の説明文が混ざっても大丈夫）',
          '3. 「AIの出力を取り込む」に貼り付ける',
          '4. エラーが出たら、表示される「AIへの修正依頼文」を同じチャットに貼る',
        ])
          Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(step, style: Theme.of(context).textTheme.bodyMedium)),
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('プロンプトの中身を見る'),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: checkpointBorder)),
              child: SelectableText(_prompt(), style: const TextStyle(fontSize: 12, height: 1.4)),
            ),
          ],
        ),
      ];
}

/// 段階のパンくずリスト。終わった段階と今の段階は押して移動できる。
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.current, required this.reachable, required this.onTap});
  final int current;
  final bool Function(int) reachable;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Row(children: [
          for (var i = 0; i < _promptSteps.length; i++) ...[
            if (i > 0) const Icon(Icons.chevron_right_rounded, size: 18, color: checkpointMuted),
            Semantics(
              button: reachable(i),
              selected: i == current,
              label: '手順${i + 1} ${_promptSteps[i]}',
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: reachable(i) ? () => onTap(i) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: i == current ? checkpointSoftGreen : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    CircleAvatar(
                      radius: 10,
                      backgroundColor: i <= current ? checkpointGreen : checkpointBorder,
                      child: i < current
                          ? const Icon(Icons.check_rounded, size: 13, color: checkpointCard)
                          : Text('${i + 1}', style: TextStyle(fontSize: 11, color: i == current ? checkpointCard : checkpointMuted)),
                    ),
                    const SizedBox(width: 6),
                    Text(_promptSteps[i], style: TextStyle(fontWeight: i == current ? FontWeight.w700 : FontWeight.w500, color: reachable(i) ? checkpointInk : checkpointMuted)),
                  ]),
                ),
              ),
            ),
          ],
        ]),
      );
}

class _FormatCard extends StatelessWidget {
  const _FormatCard({required this.label, required this.description, required this.selected, required this.demo, required this.onTap});
  final String label;
  final String description;
  final bool selected;
  final Widget demo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        label: label,
        child: Material(
          color: selected ? checkpointSoftGreen : checkpointCard,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: selected ? checkpointGreen : checkpointBorder, width: selected ? 2 : 1)),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined, size: 20, color: selected ? checkpointGreen : checkpointMuted),
                      const SizedBox(width: 6),
                      Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ]),
                    const SizedBox(height: 6),
                    Text(description, style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
                const SizedBox(width: 10),
                ExcludeSemantics(
                  child: Container(
                    width: 150,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(10), border: Border.all(color: checkpointBorder)),
                    child: demo,
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ---------------- 取り込み ----------------

class QuestionPackImportScreen extends StatefulWidget {
  const QuestionPackImportScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;
  @override
  State<QuestionPackImportScreen> createState() => _QuestionPackImportScreenState();
}

class _QuestionPackImportScreenState extends State<QuestionPackImportScreen> {
  final _text = TextEditingController();
  ValidationReport? _report;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('クリップボードに文字がありません')));
      return;
    }
    setState(() {
      _text.text = text;
      _report = null;
    });
    _check();
  }

  /// ファイルを選ぶ（Android の標準のファイル選択、新しい権限なし、D-047）。10MB を超えるものと UTF-8 以外は読まない。
  Future<void> _pickFile() async {
    try {
      final file = await widget.bridge.pickQuestionPackFile(10 * 1024 * 1024);
      if (file == null) return;
      final text = utf8.decode(file.bytes);
      setState(() {
        _text.text = text.startsWith('﻿') ? text.substring(1) : text;
        _report = null;
      });
      _check();
    } on FormatException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('文字コードを UTF-8 にして保存してください')));
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.code == 'too_large' ? 'ファイルが大きすぎます（10MBまで）' : 'ファイルを読めませんでした')));
      }
    }
  }

  Future<void> _check() async {
    FocusScope.of(context).unfocus();
    final report = validateQuestionPackText(_text.text);
    setState(() => _report = report);
    if (report.ok) {
      final registered = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => QuestionPackPreviewScreen(bridge: widget.bridge, report: report)),
      );
      if (registered == true && mounted) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Scaffold(
      appBar: AppBar(title: const Text('問題集を取り込む')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text('AIが出したJSONを貼り付けてください。前後の説明文やコードブロックの記号（```）は自動で取り除きます。', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _paste, icon: const Icon(Icons.content_paste_rounded), label: const Text('クリップボードから貼り付けて検査')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('pack_pick_file'),
            onPressed: _pickFile,
            icon: const Icon(Icons.folder_open),
            label: const Text('ファイルを選ぶ'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: 14,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            decoration: const InputDecoration(hintText: '{ "format": "checkpoint-question-pack", ... }', alignLabelWithHint: true),
            onChanged: (_) => setState(() => _report = null),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _text.text.trim().isEmpty ? null : _check, child: const Text('検査する')),
          if (r != null) ..._reportView(context, r),
        ],
      ),
    );
  }

  List<Widget> _reportView(BuildContext context, ValidationReport r) => [
        const SizedBox(height: 20),
        if (r.fixes.isNotEmpty) _issueBox(context, '自動で直したこと', r.fixes, checkpointOk),
        if (!r.ok) ...[
          Text(r.truncated ? 'JSONが途中で切れています' : '取り込めません（誤り ${r.errors.length}件）',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: checkpointNg)),
          const SizedBox(height: 8),
          Text('下の「AIへの修正依頼文をコピー」を押して、JSONを作ったAIの同じ会話に貼り付けてください。直したJSONが出てきたら、もう一度取り込みます。',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _copy(context, r.fixPrompt(), '修正依頼文をコピーしました。AIの会話に貼り付けてください'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('AIへの修正依頼文をコピー'),
          ),
          const SizedBox(height: 12),
          _issueBox(context, '誤り', r.errors.map((e) => e.toString()).toList(), checkpointNg),
          if (r.warnings.isNotEmpty) _issueBox(context, '直すとよい点', r.warnings.map((e) => e.toString()).toList(), checkpointOrange),
        ],
      ];
}

Widget _issueBox(BuildContext context, String title, List<String> lines, Color color) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withValues(alpha: 0.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        const SizedBox(height: 6),
        for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 6), child: SelectableText(l, style: const TextStyle(fontSize: 13, height: 1.4))),
      ]),
    );

// ---------------- プレビュー ----------------

class QuestionPackPreviewScreen extends StatefulWidget {
  const QuestionPackPreviewScreen({super.key, required this.bridge, required this.report});
  final NanishiniBridge bridge;
  final ValidationReport report;
  @override
  State<QuestionPackPreviewScreen> createState() => _QuestionPackPreviewScreenState();
}

class _QuestionPackPreviewScreenState extends State<QuestionPackPreviewScreen> {
  late final Map<String, dynamic> _data = widget.report.data!;
  late final QuestionPack _pack = QuestionPack.fromJson(_data);
  late final TextEditingController _title = TextEditingController(text: _pack.title);
  var _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await widget.bridge.addQuestionPack(title: _title.text.trim(), exam: _pack.exam, questionCount: _pack.questions.length, json: jsonEncode(_data));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('「${_title.text.trim()}」を登録しました。出題に使われます')));
      Navigator.pop(context, true);
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('登録できませんでした：${e.message ?? e.code}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final warnings = widget.report.warnings;
    final types = <String>{for (final q in _pack.questions) typeNames[q.type] ?? q.type};
    return Scaffold(
      appBar: AppBar(title: const Text('内容を確認')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: '問題集の名前'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          Text('${_pack.exam} ・ ${_pack.questions.length}問 ・ ${types.join('、')}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: checkpointSoftGreen, borderRadius: BorderRadius.circular(12)),
            child: const Text('AIが作った正解は間違っていることがあります。登録する前に、正解と解説を確かめてください。', style: TextStyle(fontSize: 13)),
          ),
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _issueBox(context, '直すとよい点（このまま登録もできます）', warnings.map((e) => e.toString()).toList(), checkpointOrange),
            OutlinedButton.icon(
              onPressed: () => _copy(context, widget.report.fixPrompt(), '修正依頼文をコピーしました'),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('AIへの修正依頼文をコピー'),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: _saving || _title.text.trim().isEmpty ? null : _register, child: Text(_saving ? '登録中…' : '登録する')),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuestionPackPracticeScreen(pack: _pack, title: '試しに解く'))),
            child: const Text('登録せずに試しに解く'),
          ),
          _sectionLabel(context, '問題と正解'),
          for (var i = 0; i < _pack.questions.length; i++) QuestionKeyCard(number: i + 1, question: _pack.questions[i], passage: _pack.passages[_pack.questions[i].passageId], warnings: warnings.where((w) => w.where.startsWith('questions[$i]')).toList()),
        ],
      ),
    );
  }
}

/// 問題と正解・解説の一覧表示（プレビューと詳細で使う）。
class QuestionKeyCard extends StatelessWidget {
  const QuestionKeyCard({super.key, required this.number, required this.question, this.passage, this.warnings = const [], this.stat});
  final int number;
  final PackQuestion question;
  final String? passage;
  final List<ValidationIssue> warnings;
  final QuestionStat? stat;

  @override
  Widget build(BuildContext context) {
    final q = question;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        shape: const Border(),
        title: Text('$number. ${q.question}', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text([
          typeNames[q.type] ?? q.type,
          if (q.passageId != null) '本文あり',
          if (stat != null && stat!.answerCount > 0) '${stat!.answerCount}回中 ${stat!.correctCount}回正解',
          if (warnings.isNotEmpty) '要確認 ${warnings.length}件',
        ].join(' ・ '), style: TextStyle(fontSize: 12, color: warnings.isNotEmpty ? checkpointOrange : checkpointMuted)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (passage != null) Text('本文：$passage', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(q.question, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 8),
          ..._answerKey(context),
          const SizedBox(height: 8),
          Text('解説：${q.explanation}', style: Theme.of(context).textTheme.bodySmall),
          for (final w in warnings) Padding(padding: const EdgeInsets.only(top: 6), child: Text('⚠ ${w.message}', style: const TextStyle(fontSize: 12, color: checkpointOrange))),
        ],
      ),
    );
  }

  List<Widget> _answerKey(BuildContext context) {
    Widget line(String s, {bool strong = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(s, style: TextStyle(fontSize: 14, fontWeight: strong ? FontWeight.w700 : FontWeight.w400, color: strong ? checkpointOk : checkpointInk)),
        );
    return switch (question) {
      ChoiceQuestion(:final options) => [for (final o in options) line('${o.correct ? '○' : '・'} ${o.text}', strong: o.correct)],
      InputQuestion(:final blanks) => [for (var i = 0; i < blanks.length; i++) line('${blanks[i].label ?? (blanks.length > 1 ? '空欄${i + 1}' : '正解')}：${correctAnswerText(blanks[i])}', strong: true)],
      TableQuestion(:final columns, :final rows) => [
          line(columns.join(' ｜ ')),
          for (final row in rows)
            line([
              for (final c in row)
                switch (c) {
                  FixedCell(:final text) => text,
                  EntryCell(:final spec) => '［${correctAnswerText(spec)}］',
                  SelectCell(:final answer) => '［$answer］',
                },
            ].join(' ｜ ')),
        ],
      OrderQuestion(:final items) => [for (var i = 0; i < items.length; i++) line('${i + 1}. ${items[i]}', strong: true)],
      GroupQuestion(:final groups) => [for (final g in groups) line('${g.name}：${g.items.join('、')}', strong: true)],
      FillQuestion(:final segments, :final blanks, :final extraWords) => [
          line(segments.map((s) => s.blankIndex == null ? s.text : '［${blanks[s.blankIndex!]}］').join(), strong: true),
          if (extraWords.isNotEmpty) line('誤りの語：${extraWords.join('、')}'),
        ],
    };
  }
}

// ---------------- 詳細 ----------------

class QuestionPackDetailScreen extends StatefulWidget {
  const QuestionPackDetailScreen({super.key, required this.bridge, required this.summary});
  final NanishiniBridge bridge;
  final QuestionPackSummary summary;
  @override
  State<QuestionPackDetailScreen> createState() => _QuestionPackDetailScreenState();
}

class _QuestionPackDetailScreenState extends State<QuestionPackDetailScreen> {
  QuestionPack? _pack;
  Map<String, QuestionStat> _stats = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final json = await widget.bridge.getQuestionPackJson(widget.summary.id);
      final pack = QuestionPack.fromJson((jsonDecode(json) as Map).cast<String, dynamic>());
      final stats = await widget.bridge.getQuestionPackStats(widget.summary.id);
      if (mounted) setState(() { _pack = pack; _stats = stats; });
    } catch (e) {
      if (mounted) setState(() => _error = '問題集を読み込めませんでした（$e）');
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('問題集を削除'),
        content: Text('「${widget.summary.title}」と解答の記録を削除します。元に戻せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('やめる')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('削除する')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.bridge.deleteQuestionPack(widget.summary.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final pack = _pack;
    return Scaffold(
      appBar: AppBar(title: Text(widget.summary.title), actions: [IconButton(tooltip: '削除', icon: const Icon(Icons.delete_outline), onPressed: _delete)]),
      body: _error != null
          ? Padding(padding: const EdgeInsets.all(20), child: Text(_error!))
          : pack == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    Text('${pack.exam} ・ ${pack.questions.length}問', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => QuestionPackPracticeScreen(pack: pack, title: widget.summary.title, bridge: widget.bridge, packId: widget.summary.id)));
                        final stats = await widget.bridge.getQuestionPackStats(widget.summary.id);
                        if (mounted) setState(() => _stats = stats);
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('解いてみる'),
                    ),
                    _sectionLabel(context, '問題と正解'),
                    for (var i = 0; i < pack.questions.length; i++)
                      QuestionKeyCard(number: i + 1, question: pack.questions[i], passage: pack.passages[pack.questions[i].passageId], stat: _stats[pack.questions[i].id]),
                  ],
                ),
    );
  }
}

// ---------------- 練習 ----------------

class QuestionPackPracticeScreen extends StatefulWidget {
  const QuestionPackPracticeScreen({super.key, required this.pack, required this.title, this.bridge, this.packId, this.random});
  final QuestionPack pack;
  final String title;

  /// 記録する場合だけ渡す（プレビューの「試しに解く」は記録しない）。
  final NanishiniBridge? bridge;
  final String? packId;
  final Random? random;
  @override
  State<QuestionPackPracticeScreen> createState() => _QuestionPackPracticeScreenState();
}

class _QuestionPackPracticeScreenState extends State<QuestionPackPracticeScreen> {
  late final List<QuestionUnit> _units = widget.pack.units;
  final _answered = <AnsweredQuestion>[];
  var _index = 0;

  Future<void> _unitFinished(List<AnsweredQuestion> answered) async {
    final bridge = widget.bridge;
    final packId = widget.packId;
    if (bridge != null && packId != null) {
      try {
        await bridge.recordQuestionPackResults(packId, {for (final a in answered) a.question.id: a.result.outcome.wire});
      } on PlatformException {
        // 記録に失敗しても練習は続ける。
      }
    }
    if (!mounted) return;
    setState(() {
      _answered.addAll(answered);
      _index++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _units.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: done
          ? ListView(padding: const EdgeInsets.all(20), children: [
              Text('おつかれさまでした', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(resultSummary(_answered), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              for (final a in _answered)
                ListTile(
                  dense: true,
                  leading: Icon(a.result.outcome == Outcome.correct ? Icons.check_circle_rounded : Icons.cancel_rounded, color: outcomeColor(a.result.outcome)),
                  title: Text(a.question.question, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(a.result.outcome.label),
                ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('戻る')),
            ])
          : UnitPlayer(
              key: ValueKey(_index),
              unit: _units[_index],
              random: widget.random,
              header: Text('${_index + 1} / ${_units.length}', style: Theme.of(context).textTheme.bodySmall),
              finishLabel: _index + 1 < _units.length ? '次へ' : '結果を見る',
              onFinished: _unitFinished,
            ),
    );
  }
}
