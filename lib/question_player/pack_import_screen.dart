import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge.dart';
import '../question_engine/question_engine.dart';
import '../question_engine/repository.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_ui.dart';

/// 取り込んだ問題集の置き場（アプリ専用のフォルダ）。
Future<QuestionPackRepository> openPackRepository(NanishiniBridge bridge) async =>
    QuestionPackRepository(Directory(await bridge.questionPackDirectory()));

/// 取り込み前に読み取った結果。問題エンジンで検証済みか、だめだった理由を持つ。
class PackCandidate {
  PackCandidate._(this.pack, this.issues, this.message);
  factory PackCandidate.read(String text, {QuestionPackCodec codec = const QuestionPackCodec()}) {
    final source = text.startsWith('﻿') ? text.substring(1) : text;
    if (source.trim().isEmpty) return PackCandidate._(null, const [], 'JSON が空です');
    try {
      return PackCandidate._(codec.decode(source), const [], null);
    } on PackValidationException catch (e) {
      return PackCandidate._(null, e.issues, null);
    } on FormatException {
      return PackCandidate._(null, const [], 'JSON として読めませんでした。全体を貼り付けたか確かめてください');
    }
  }
  factory PackCandidate.bytes(List<int> bytes) {
    try {
      return PackCandidate.read(utf8.decode(bytes));
    } on FormatException {
      return PackCandidate._(null, const [], '文字コードを UTF-8 にして保存してください');
    }
  }

  final QuestionPack? pack;
  final List<ValidationIssue> issues;
  final String? message;
  bool get ok => pack != null;
}

/// 既に同じ問題集があるか。
enum PackStatus { fresh, newer, notNewer }

PackStatus packStatus(QuestionPack incoming, QuestionPack? existing) {
  if (existing == null) return PackStatus.fresh;
  return incoming.revision > existing.revision ? PackStatus.newer : PackStatus.notNewer;
}

/// 形式ごとの問題数（プレビュー用）。
Map<String, int> countByType(QuestionPack pack) {
  final out = <String, int>{};
  for (final q in pack.questions) {
    final label = switch (q.type) {
      'single_choice' => '1つ選ぶ',
      'multiple_choice' => '複数選ぶ',
      'entry' => '入力',
      'grid' => '表',
      'interaction' when q.data['mode'] == 'ordering' => '並べ替え',
      'interaction' => '分類',
      'word_bank' => '穴埋め',
      'self_review' => '自己採点',
      _ => q.type,
    };
    out[label] = (out[label] ?? 0) + 1;
  }
  return out;
}

/// 問題集の取り込み（TASK-005、QUESTION_ENGINE_SPEC §4）。
///
/// ファイルを選ぶか貼り付ける → 検証（だめなら場所と理由）→ プレビュー → 作者・出典・利用許諾の確認 → 保存。
/// 確認するまで保存しない。同じ問題集は版（revision）が新しい時だけ置き換える。
class PackImportScreen extends StatefulWidget {
  const PackImportScreen({super.key, required this.repository, required this.pickFile});
  final Future<QuestionPackRepository> Function() repository;

  /// 選んだファイルの中身。やめた時は null。
  final Future<PickedPackFile?> Function(int maxBytes) pickFile;

  @override
  State<PackImportScreen> createState() => _PackImportScreenState();
}

class _PackImportScreenState extends State<PackImportScreen> {
  final paste = TextEditingController();
  PackCandidate? candidate;
  QuestionPack? existing;
  String? fileName;
  bool confirmed = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    paste.dispose();
    super.dispose();
  }

  Future<void> _check(PackCandidate c, {String? name}) async {
    QuestionPack? found;
    String? failure;
    if (c.ok) {
      try {
        found = await (await widget.repository()).load(c.pack!.packId);
      } catch (_) {
        failure = '保存済みの問題集を確かめられませんでした';
      }
    }
    if (!mounted) return;
    setState(() {
      candidate = c;
      existing = found;
      fileName = name;
      confirmed = false;
      error = failure;
    });
  }

  Future<void> _pick() async {
    setState(() => error = null);
    try {
      final file = await widget.pickFile(const QuestionPackCodec().maxBytes);
      if (file == null) return;
      await _check(PackCandidate.bytes(file.bytes), name: file.name);
    } on PlatformException catch (e) {
      setState(() => error = e.code == 'too_large' ? 'ファイルが大きすぎます（10MBまで）' : 'ファイルを読めませんでした');
    }
  }

  Future<void> _save() async {
    final c = candidate!;
    setState(() => busy = true);
    try {
      await (await widget.repository()).save(c.pack!, expectedRevision: existing?.revision);
      if (mounted) Navigator.pop(context, c.pack!.packId);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = '保存できませんでした。もう一度選び直してください';
        });
      }
    }
  }

  void _reset() => setState(() {
    candidate = null;
    existing = null;
    fileName = null;
    confirmed = false;
    error = null;
  });

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    return Scaffold(
      appBar: AppBar(title: const Text('問題集を取り込む')),
      body: SafeArea(
        top: false,
        child: c == null ? _choose(context) : (c.ok ? _preview(context, c.pack!) : _problems(context, c)),
      ),
    );
  }

  Widget _errorText(BuildContext context) => error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(error!, key: const ValueKey('import_error'), style: TextStyle(color: JourneyColors.of(context).verm)),
        );

  Widget _choose(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      const Caption('チェックポイント形式（.cpq.json）の問題集を取り込みます。端末の中だけに保存し、どこにも送りません。'),
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const ValueKey('import_pick'),
        onPressed: _pick,
        icon: const Icon(Icons.folder_open),
        label: const Text('ファイルを選ぶ'),
      ),
      _errorText(context),
      const SizedBox(height: 24),
      Text('または、JSON を貼り付ける', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      const Caption('生成AIに作ってもらった JSON をそのまま貼り付けられます。'),
      const SizedBox(height: 8),
      TextField(
        key: const ValueKey('import_paste'),
        controller: paste,
        minLines: 6,
        maxLines: 12,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: const InputDecoration(hintText: '{ "formatVersion": "1.0.0", ... }'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('import_check_paste'),
        onPressed: () => _check(PackCandidate.read(paste.text)),
        child: const Text('貼り付けた内容を確かめる'),
      ),
    ],
  );

  Widget _problems(BuildContext context, PackCandidate c) {
    final shown = c.issues.take(30).toList();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            children: [
              Text('取り込めませんでした', key: const ValueKey('import_failed'), style: headline(22, color: JourneyColors.of(context).ink)),
              const SizedBox(height: 8),
              Caption(c.message ?? '直すところが${c.issues.length}か所あります。作ったところ（エディタや生成AI）で直してから、もう一度取り込んでください。'),
              const SizedBox(height: 12),
              for (final i in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: JourneyCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Caption(i.path), Text(i.message)],
                    ),
                  ),
                ),
              if (c.issues.length > shown.length) Caption('ほか${c.issues.length - shown.length}か所'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _reset, child: const Text('選び直す')),
          ),
        ),
      ],
    );
  }

  Widget _preview(BuildContext context, QuestionPack pack) {
    final col = JourneyColors.of(context);
    final d = pack.data;
    final status = packStatus(pack, existing);
    final exam = d['exam'] as Map<String, dynamic>?;
    final examText = exam == null ? null : [exam['name'], exam['level'], exam['subject']].whereType<String>().where((s) => s.isNotEmpty).join('・');
    Widget row(String label, String? value) => value == null || value.trim().isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Caption(label), Text(value)]),
          );
    final counts = countByType(pack);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            children: [
              Text(pack.title, key: const ValueKey('import_title'), style: headline(22, color: col.ink)),
              const SizedBox(height: 4),
              Caption('${pack.questions.length}問・版 ${pack.revision}${fileName == null ? '' : '・$fileName'}'),
              const SizedBox(height: 12),
              JourneyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    row('作者', d['authorName'] as String?),
                    row('出典', d['source'] as String? ?? '（書かれていません）'),
                    row('利用許諾', d['license'] as String? ?? '（書かれていません）'),
                    row('試験', examText),
                    row('説明', d['description'] as String?),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [for (final e in counts.entries) Chip(label: Text('${e.key} ${e.value}'))],
              ),
              const SizedBox(height: 12),
              Text('最初の問題', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final q in pack.questions.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('・${q.prompt}', maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              const SizedBox(height: 12),
              if (status == PackStatus.newer)
                JourneyCard(
                  sand: true,
                  child: Text('「${existing!.title}」（版 ${existing!.revision}）を、この版に置き換えます。', key: const ValueKey('import_replace')),
                ),
              if (status == PackStatus.notNewer)
                JourneyCard(
                  sand: true,
                  child: Text(
                    '同じ問題集（版 ${existing!.revision}）を取り込み済みです。置き換えるには、版の数字を大きくしたファイルを使ってください。',
                    key: const ValueKey('import_duplicate'),
                  ),
                ),
              if (status != PackStatus.notNewer) ...[
                const SizedBox(height: 4),
                CheckboxListTile(
                  key: const ValueKey('import_confirm'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: confirmed,
                  onChanged: (v) => setState(() => confirmed = v ?? false),
                  title: const Text('作者・出典・利用許諾を確認しました'),
                  subtitle: const Text('生成AIで作った問題は、答えと解説に誤りがないか解きながら確かめてください。'),
                ),
              ],
              _errorText(context),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (status != PackStatus.notNewer)
                FilledButton(
                  key: const ValueKey('import_save'),
                  onPressed: confirmed && !busy ? _save : null,
                  child: Text(status == PackStatus.newer ? '置き換える' : '取り込む'),
                ),
              TextButton(onPressed: busy ? null : _reset, child: const Text('選び直す')),
            ],
          ),
        ),
      ],
    );
  }
}
