import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../question_engine/question_engine.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_ui.dart';

/// 6方式＋自己採点の共通プレイヤー（TASK-004、QUESTION_ENGINE_SPEC §1・§2）。
///
/// 解く → 提出（未回答なら理由を出して止める）→ 答え合わせ → ［答え合わせを確認した］。
/// 採点は問題エンジンの [gradeQuestion]。正誤は先へ進む条件にしない（D-Q03）：
/// [onReviewed] は正解・不正解・部分正解・自己採点のどれでも、答え合わせを見た後に呼ぶ。
class QuestionPlayer extends StatefulWidget {
  const QuestionPlayer({
    super.key,
    required this.question,
    required this.onReviewed,
    this.reviewLabel = '答え合わせを確認した',
    this.random,
  });

  final Question question;
  final void Function(QuestionAnswer answer, GradeResult result) onReviewed;
  final String reviewLabel;

  /// shuffleOptions の並べ替えに使う。テストで固定する。
  final math.Random? random;

  @override
  State<QuestionPlayer> createState() => _QuestionPlayerState();
}

class _QuestionPlayerState extends State<QuestionPlayer> {
  Map<String, dynamic> get q => widget.question.data;
  String get type => widget.question.type;
  String? get mode => q['mode'] as String?;

  // 回答の状態（形式ごとに使う分だけ）
  String? single;
  final multi = <String>{};
  final inputs = <String, TextEditingController>{};
  late List<String> order;
  final assignments = <String, String>{};
  bool attempted = false;
  SelfRating? rating;

  late final List<Map<String, dynamic>> options;
  GradeResult? result;
  QuestionAnswer? submitted;
  String? problem;

  @override
  void initState() {
    super.initState();
    final raw = ((q['options'] as List?) ?? const []).cast<Map<String, dynamic>>().toList();
    if (q['shuffleOptions'] == true) raw.shuffle(widget.random ?? math.Random());
    options = raw;
    order = ((q['items'] as List?) ?? const []).map((e) => e['id'] as String).toList();
    for (final key in _inputKeys()) {
      inputs[key] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final c in inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _inputKeys() {
    if (type == 'entry') return [for (final f in q['fields'] as List) f['id'] as String];
    if (type == 'grid') {
      return [
        for (final row in q['rows'] as List)
          for (final c in row['cells'] as List)
            if (c['mode'] != 'static') gridCellKey(row['id'] as String, c['columnId'] as String),
      ];
    }
    return const [];
  }

  QuestionAnswer _answer() => switch (type) {
    'single_choice' => SingleChoiceAnswer(single),
    'multiple_choice' => MultipleChoiceAnswer(multi),
    'entry' || 'grid' => InputAnswer({
      for (final e in inputs.entries)
        if (e.value.text.trim().isNotEmpty) e.key: e.value.text,
    }),
    'interaction' when mode == 'ordering' => OrderingAnswer(order),
    'interaction' || 'word_bank' => AssignmentAnswer(assignments),
    _ => SelfReviewAnswer(attempted: attempted, rating: rating),
  };

  void _submit() {
    final answer = _answer();
    final graded = gradeQuestion(widget.question, answer);
    if (!graded.canSubmit) {
      setState(() => problem = _problemText(graded.issues));
      return;
    }
    setState(() {
      problem = null;
      submitted = answer;
      result = graded;
    });
  }

  String _problemText(List<ValidationIssue> issues) {
    if (issues.any((i) => i.code == 'invalid_number')) return '数値は半角・全角の数字で入力してください（例：150000、-2.5）';
    if (issues.any((i) => i.code == 'token_reuse')) return '同じ語は1回だけ使えます';
    if (issues.any((i) => i.code == 'selection_bounds')) return _selectionHint();
    return 'まだ答えていないところがあります';
  }

  String _selectionHint() {
    final min = (q['minSelections'] as num?)?.toInt() ?? 1;
    final max = (q['maxSelections'] as num?)?.toInt() ?? options.length;
    if (min == max) return '$min個選んでください';
    return '$min〜$max個選んでください';
  }

  @override
  Widget build(BuildContext context) {
    final graded = result;
    if (type == 'self_review') return _selfReview(context);
    return graded == null ? _asking(context) : _review(context, graded);
  }

  // ---- レイアウト ----

  Widget _layout(BuildContext context, {required List<Widget> content, required List<Widget> footer}) => Column(
    children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 12), children: content),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: footer),
      ),
    ],
  );

  Widget _prompt(BuildContext context) {
    final c = JourneyColors.of(context);
    return JourneyCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Text(widget.question.prompt, style: headline(20, color: c.ink, height: 1.4)),
    );
  }

  Widget _asking(BuildContext context) {
    final c = JourneyColors.of(context);
    return _layout(
      context,
      content: [
        _prompt(context),
        const SizedBox(height: 12),
        ..._editor(context),
        if (problem != null) ...[
          const SizedBox(height: 12),
          Text(problem!, key: const ValueKey('player_problem'), style: TextStyle(color: c.verm)),
        ],
        const SizedBox(height: 12),
        const Caption('正解でなくても先へ進めます。'),
      ],
      footer: [FilledButton(key: const ValueKey('player_submit'), onPressed: _submit, child: const Text('答える'))],
    );
  }

  List<Widget> _editor(BuildContext context) => switch (type) {
    'single_choice' => [
      for (final o in options) ...[
        _Choice(
          key: ValueKey('option_${o['id']}'),
          label: o['label'] as String,
          selected: single == o['id'],
          multiple: false,
          onTap: () => setState(() => single = o['id'] as String),
        ),
        const SizedBox(height: 8),
      ],
    ],
    'multiple_choice' => [
      Caption(_selectionHint()),
      const SizedBox(height: 8),
      for (final o in options) ...[
        _Choice(
          key: ValueKey('option_${o['id']}'),
          label: o['label'] as String,
          selected: multi.contains(o['id']),
          multiple: true,
          onTap: () => setState(() => multi.contains(o['id']) ? multi.remove(o['id']) : multi.add(o['id'] as String)),
        ),
        const SizedBox(height: 8),
      ],
    ],
    'entry' => [
      for (final f in q['fields'] as List) ...[
        TextField(
          key: ValueKey('field_${f['id']}'),
          controller: inputs[f['id']],
          keyboardType: f['mode'] == 'number'
              ? const TextInputType.numberWithOptions(signed: true, decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(
            labelText: f['label'] as String?,
            suffixText: f['unit'] as String?,
          ),
        ),
        const SizedBox(height: 12),
      ],
    ],
    'grid' => [_GridEditor(question: q, inputs: inputs)],
    'interaction' when mode == 'ordering' => [_orderingEditor(context)],
    'interaction' => [_groupingEditor(context)],
    'word_bank' => [_wordBankEditor(context)],
    _ => const [],
  };

  String _itemLabel(String id) =>
      ((q['items'] as List).firstWhere((e) => e['id'] == id, orElse: () => {'label': id}))['label'] as String;

  /// 並べ替え：ドラッグのほか、↑↓ボタンで動かせる（ドラッグできない人・読み上げのため）。
  Widget _orderingEditor(BuildContext context) {
    final c = JourneyColors.of(context);
    void move(int from, int to) => setState(() {
      final id = order.removeAt(from);
      order.insert(to, id);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Caption('上から順に並べます。↑↓で動かせます。'),
        const SizedBox(height: 8),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: move,
          children: [
            for (var i = 0; i < order.length; i++)
              Padding(
                key: ValueKey('order_${order[i]}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: JourneyCard(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(Icons.drag_indicator, color: c.muted),
                        ),
                      ),
                      Text('${i + 1}', style: TextStyle(color: c.muted)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(_itemLabel(order[i]))),
                      IconButton(
                        key: ValueKey('up_${order[i]}'),
                        tooltip: '上へ',
                        onPressed: i == 0 ? null : () => move(i, i - 1),
                        icon: const Icon(Icons.arrow_upward),
                      ),
                      IconButton(
                        key: ValueKey('down_${order[i]}'),
                        tooltip: '下へ',
                        onPressed: i == order.length - 1 ? null : () => move(i, i + 1),
                        icon: const Icon(Icons.arrow_downward),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// 分類：項目ごとにグループを選ぶ（ドラッグを使わない）。
  Widget _groupingEditor(BuildContext context) {
    final groups = (q['groups'] as List).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in (q['items'] as List).cast<Map<String, dynamic>>()) ...[
          JourneyCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item['label'] as String, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final g in groups)
                      ChoiceChip(
                        key: ValueKey('group_${item['id']}_${g['id']}'),
                        label: Text(g['label'] as String),
                        selected: assignments[item['id']] == g['id'],
                        onSelected: (_) => setState(() => assignments[item['id'] as String] = g['id'] as String),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  /// 語群穴埋め：空欄ごとに語を選ぶ。再利用できない時は使った語を選べなくする。
  Widget _wordBankEditor(BuildContext context) {
    final c = JourneyColors.of(context);
    final tokens = (q['tokens'] as List).cast<Map<String, dynamic>>();
    final reuse = q['reuseTokens'] == true;
    final pieces = <Widget>[];
    for (final s in (q['segments'] as List).cast<Map<String, dynamic>>()) {
      if (s['kind'] == 'text') {
        pieces.add(Text(s['value'] as String, style: TextStyle(fontSize: 17, color: c.ink, height: 1.8)));
        continue;
      }
      final blank = s['id'] as String;
      final usedElsewhere = {
        for (final e in assignments.entries)
          if (e.key != blank) e.value,
      };
      pieces.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: DropdownButton<String>(
            key: ValueKey('blank_$blank'),
            value: assignments[blank],
            hint: Text('（$blank）'),
            onChanged: (v) => setState(() => v == null ? assignments.remove(blank) : assignments[blank] = v),
            items: [
              for (final t in tokens)
                DropdownMenuItem(
                  value: t['id'] as String,
                  enabled: reuse || !usedElsewhere.contains(t['id']),
                  child: Text(
                    t['label'] as String,
                    style: TextStyle(color: reuse || !usedElsewhere.contains(t['id']) ? null : c.muted),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return JourneyCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: pieces),
    );
  }

  // ---- 答え合わせ ----

  Widget _review(BuildContext context, GradeResult graded) {
    final c = JourneyColors.of(context);
    final (title, color) = switch (graded.grade) {
      Grade.correct => ('正解', c.moss),
      Grade.partial => ('一部正解', c.teal),
      Grade.incorrect => ('ちがいました', c.verm),
      Grade.selfReviewed => ('自己採点しました', c.teal),
      Grade.ungraded => ('答え合わせ', c.muted),
    };
    return _layout(
      context,
      content: [
        Text(title, key: const ValueKey('player_grade'), style: headline(26, color: color)),
        const SizedBox(height: 12),
        _prompt(context),
        const SizedBox(height: 12),
        ..._details(context, graded),
        const SizedBox(height: 12),
        JourneyCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Caption('解説'),
              const SizedBox(height: 4),
              Text(widget.question.explanation),
            ],
          ),
        ),
      ],
      footer: [
        FilledButton(
          key: const ValueKey('player_reviewed'),
          onPressed: () => widget.onReviewed(submitted!, graded),
          child: Text(widget.reviewLabel),
        ),
      ],
    );
  }

  String _optionLabel(Object? id) =>
      (options.firstWhere((o) => o['id'] == id, orElse: () => {'label': '$id'}))['label'] as String;

  String _tokenLabel(Object? id) => id == null
      ? '（空欄）'
      : ((q['tokens'] as List).firstWhere((t) => t['id'] == id, orElse: () => {'label': '$id'}))['label'] as String;

  String _groupLabel(Object? id) => id == null
      ? '（未選択）'
      : ((q['groups'] as List).firstWhere((g) => g['id'] == id, orElse: () => {'label': '$id'}))['label'] as String;

  String _fieldLabel(String key) {
    if (type == 'entry') {
      return ((q['fields'] as List).firstWhere((f) => f['id'] == key))['label'] as String? ?? key;
    }
    final ids = gridKeyParts(key);
    final row = (q['rows'] as List).firstWhere((r) => r['id'] == ids.$1);
    final col = (q['columns'] as List).firstWhere((c) => c['id'] == ids.$2);
    return '${row['title']}・${col['title']}';
  }

  String _expectedText(Object? expected) {
    if (expected is List) return expected.join('／');
    if (expected is double && expected == expected.roundToDouble()) return expected.toInt().toString();
    return '$expected';
  }

  List<Widget> _details(BuildContext context, GradeResult graded) {
    switch (type) {
      case 'single_choice':
        final d = graded.details.single;
        return [
          _DetailRow(label: '正答', value: _optionLabel(d.expected), correct: true),
          if (!d.correct) _DetailRow(label: 'あなたの答え', value: _optionLabel(d.actual), correct: false),
        ];
      case 'multiple_choice':
        return [
          for (final d in graded.details)
            if (d.expected == true || d.actual == true)
              _DetailRow(
                label: d.expected == true ? (d.actual == true ? '選べた' : '選び忘れ') : '正答ではない',
                value: _optionLabel(d.id),
                correct: d.correct,
              ),
        ];
      case 'entry':
      case 'grid':
        return [
          for (final d in graded.details)
            _DetailRow(
              label: _fieldLabel(d.id),
              value: d.correct ? '${d.actual}' : '正答 ${_expectedText(d.expected)}（あなた：${d.actual}）',
              correct: d.correct,
            ),
        ];
      case 'interaction' when mode == 'ordering':
        return [
          for (final d in graded.details)
            _DetailRow(
              label: '${int.parse(d.id) + 1}番目',
              value: d.correct ? _itemLabel(d.expected as String) : '正答 ${_itemLabel(d.expected as String)}（あなた：${_itemLabel(d.actual as String)}）',
              correct: d.correct,
            ),
        ];
      case 'interaction':
        return [
          for (final d in graded.details)
            _DetailRow(
              label: _itemLabel(d.id),
              value: d.correct ? _groupLabel(d.expected) : '正答 ${_groupLabel(d.expected)}（あなた：${_groupLabel(d.actual)}）',
              correct: d.correct,
            ),
        ];
      case 'word_bank':
        return [
          for (final d in graded.details)
            _DetailRow(
              label: '空欄 ${d.id}',
              value: d.correct ? _tokenLabel(d.expected) : '正答 ${_tokenLabel(d.expected)}（あなた：${_tokenLabel(d.actual)}）',
              correct: d.correct,
            ),
        ];
    }
    return const [];
  }

  // ---- 自己採点 ----

  static const _activity = {
    'paper': '紙に書いて解く',
    'pc': 'パソコンで取り組む',
    'oral': '声に出して答える',
    'practical': '実際に手を動かす',
    'essay': '文章で書く',
    'other': '取り組む',
  };

  /// 自己採点：取り組んだ → 模範解答と評価基準を見る → 自分で評価 → 確認。
  /// 評価しなくても先へ進める（ungraded）。自動で正解にはしない。
  Widget _selfReview(BuildContext context) {
    final c = JourneyColors.of(context);
    if (!attempted) {
      return _layout(
        context,
        content: [
          _prompt(context),
          const SizedBox(height: 12),
          Caption('${_activity[q['activityMode']] ?? '取り組む'}問題です。終わったら下のボタンを押してください。'),
        ],
        footer: [
          FilledButton(
            key: const ValueKey('player_attempted'),
            onPressed: () => setState(() => attempted = true),
            child: const Text('取り組んだ'),
          ),
        ],
      );
    }
    final rubric = q['reviewRubric'] as String?;
    return _layout(
      context,
      content: [
        Text('模範解答', style: headline(22, color: c.ink)),
        const SizedBox(height: 12),
        _prompt(context),
        const SizedBox(height: 12),
        JourneyCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Caption('模範解答'),
              const SizedBox(height: 4),
              Text(q['modelAnswer'] as String? ?? ''),
              if (rubric != null && rubric.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Caption('見るところ'),
                const SizedBox(height: 4),
                Text(rubric),
              ],
              const SizedBox(height: 12),
              const Caption('解説'),
              const SizedBox(height: 4),
              Text(widget.question.explanation),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Caption('自分で答え合わせ'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (r, label) in const [
              (SelfRating.correct, 'できた'),
              (SelfRating.partial, '一部できた'),
              (SelfRating.incorrect, 'できなかった'),
            ])
              ChoiceChip(
                key: ValueKey('rating_${r.name}'),
                label: Text(label),
                selected: rating == r,
                onSelected: (_) => setState(() => rating = rating == r ? null : r),
              ),
          ],
        ),
      ],
      footer: [
        FilledButton(
          key: const ValueKey('player_reviewed'),
          onPressed: () {
            final answer = SelfReviewAnswer(attempted: true, rating: rating);
            widget.onReviewed(answer, gradeQuestion(widget.question, answer));
          },
          child: Text(widget.reviewLabel),
        ),
      ],
    );
  }
}

/// gridCellKey の逆。行・列のIDに記号が入っていても分けられる。
(String, String) gridKeyParts(String key) {
  final ids = (jsonDecode(key) as List).cast<String>();
  return (ids[0], ids[1]);
}

class _GridEditor extends StatelessWidget {
  const _GridEditor({required this.question, required this.inputs});
  final Map<String, dynamic> question;
  final Map<String, TextEditingController> inputs;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final columns = (question['columns'] as List).cast<Map<String, dynamic>>();
    final rows = (question['rows'] as List).cast<Map<String, dynamic>>();
    Widget cell(Widget child) => Padding(padding: const EdgeInsets.all(6), child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Caption('表が広い時は左右に動かせます。'),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder.all(color: c.hair),
            children: [
              TableRow(
                decoration: BoxDecoration(color: c.sand),
                children: [
                  cell(const SizedBox()),
                  for (final col in columns) cell(Text(col['title'] as String, style: const TextStyle(fontWeight: FontWeight.w700))),
                ],
              ),
              for (final row in rows)
                TableRow(
                  children: [
                    cell(Text(row['title'] as String, style: const TextStyle(fontWeight: FontWeight.w700))),
                    for (final col in columns) cell(_cell(row, col['id'] as String)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(Map<String, dynamic> row, String columnId) {
    final spec = (row['cells'] as List).cast<Map<String, dynamic>>().where((c) => c['columnId'] == columnId).firstOrNull;
    if (spec == null) return const SizedBox();
    if (spec['mode'] == 'static') return Text('${spec['value'] ?? ''}');
    final key = gridCellKey(row['id'] as String, columnId);
    return SizedBox(
      width: 120,
      child: TextField(
        key: ValueKey('cell_${row['id']}_$columnId'),
        controller: inputs[key],
        keyboardType: spec['mode'] == 'number'
            ? const TextInputType.numberWithOptions(signed: true, decimal: true)
            : TextInputType.text,
        decoration: InputDecoration(isDense: true, suffixText: spec['unit'] as String?, hintText: '入力'),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({super.key, required this.label, required this.selected, required this.multiple, required this.onTap});
  final String label;
  final bool selected;
  final bool multiple;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final icon = multiple
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : (selected ? Icons.radio_button_checked : Icons.radio_button_unchecked);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.sand : c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(journeyRadius),
          side: BorderSide(color: selected ? c.ink : c.hair),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(journeyRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              children: [
                Icon(icon, color: selected ? c.ink : c.muted),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: TextStyle(fontSize: 16, color: c.ink))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, required this.correct});
  final String label;
  final String value;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(correct ? '○' : '×', style: TextStyle(color: correct ? c.moss : c.verm, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Caption(label), Text(value)],
            ),
          ),
        ],
      ),
    );
  }
}
