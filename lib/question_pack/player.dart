import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'grading.dart';
import 'model.dart';

/// 出題単位（本文を共有する問題のまとまり、または1問）を解いて答え合わせするまで。
/// アプリ内の練習とゲート（オーバーレイ）の両方で使う。

class AnsweredQuestion {
  const AnsweredQuestion(this.question, this.response, this.result);
  final PackQuestion question;
  final QuestionResponse response;
  final QuestionResult result;
}

/// 出題ごとの並べ替え（選択肢・並べ替えの初期順・分類の項目・語群）。
class QuestionShuffle {
  QuestionShuffle._(this.order);

  /// 表示順に並べた元の位置。
  final List<int> order;

  factory QuestionShuffle.forQuestion(PackQuestion q, Random random) {
    final n = switch (q) {
      ChoiceQuestion(:final options) => options.length,
      OrderQuestion(:final items) => items.length,
      GroupQuestion() => groupItems(q).length,
      FillQuestion(:final wordPool) => wordPool.length,
      _ => 0,
    };
    final order = List<int>.generate(n, (i) => i)..shuffle(random);
    // 並べ替えは、初期の並びが正解と同じにならないようにする。
    if (q is OrderQuestion && n >= 2) {
      while (_isIdentity(order)) {
        order.shuffle(random);
      }
    }
    return QuestionShuffle._(order);
  }

  static bool _isIdentity(List<int> o) {
    for (var i = 0; i < o.length; i++) {
      if (o[i] != i) return false;
    }
    return true;
  }
}

class UnitPlayer extends StatefulWidget {
  const UnitPlayer({
    super.key,
    required this.unit,
    required this.finishLabel,
    required this.onFinished,
    this.header,
    this.random,
  });

  final QuestionUnit unit;
  final String finishLabel;
  final ValueChanged<List<AnsweredQuestion>> onFinished;
  final Widget? header;
  final Random? random;

  @override
  State<UnitPlayer> createState() => _UnitPlayerState();
}

class _UnitPlayerState extends State<UnitPlayer> {
  late final List<QuestionShuffle> _shuffles;
  final _responses = <int, QuestionResponse>{};
  final _answered = <AnsweredQuestion>[];
  final _scroll = ScrollController();
  var _index = 0;
  var _reviewing = false;
  var _finished = false;

  @override
  void initState() {
    super.initState();
    final random = widget.random ?? Random();
    _shuffles = [for (final q in widget.unit.questions) QuestionShuffle.forQuestion(q, random)];
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _submit() {
    final q = widget.unit.questions[_index];
    final r = _responses[_index] ?? (q is OrderQuestion ? OrderResponse(_shuffles[_index].order) : null);
    if (r == null || !isResponseComplete(q, r)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('まだ答えていない欄があります')));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _answered.add(AnsweredQuestion(q, r, gradeQuestion(q, r)));
      if (_index + 1 < widget.unit.questions.length) {
        _index++;
      } else {
        _reviewing = true;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _toTop());
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.unit;
    final total = unit.questions.length;
    final children = <Widget>[
      if (widget.header != null) ...[widget.header!, const SizedBox(height: 16)],
      if (unit.passage != null) ...[_PassageCard(unit.passage!), const SizedBox(height: 16)],
    ];
    if (!_reviewing) {
      final q = unit.questions[_index];
      children.addAll([
        if (total > 1) Text('問題 ${_index + 1} / $total', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(q.question, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 18, height: 1.5)),
        const SizedBox(height: 16),
        QuestionAnswerInput(
          key: ValueKey('answer-$_index-${q.id}'),
          question: q,
          shuffle: _shuffles[_index],
          onChanged: (r) => _responses[_index] = r,
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _submit, child: const Text('解答する')),
      ]);
    } else {
      final correct = _answered.where((a) => a.result.outcome == Outcome.correct).length;
      children.addAll([
        Text('答え合わせ', style: Theme.of(context).textTheme.titleLarge),
        if (total > 1) Text('$total問中 $correct問正解', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        for (var i = 0; i < _answered.length; i++) ...[
          AnswerReview(answered: _answered[i], shuffle: _shuffles[i], number: total > 1 ? i + 1 : null),
          const SizedBox(height: 16),
        ],
        FilledButton(
          onPressed: _finished
              ? null
              : () {
                  setState(() => _finished = true);
                  widget.onFinished(List.unmodifiable(_answered));
                },
          child: Text(widget.finishLabel),
        ),
      ]);
    }
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: children,
    );
  }
}

class _PassageCard extends StatelessWidget {
  const _PassageCard(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(14), border: Border.all(color: checkpointBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('本文', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          SelectableText(text, style: Theme.of(context).textTheme.bodyLarge),
        ]),
      );
}

String optionLabel(int i) => i < 26 ? String.fromCharCode(0x41 + i) : '${i + 1}';

// ---------------- 回答の入力 ----------------

class QuestionAnswerInput extends StatelessWidget {
  const QuestionAnswerInput({super.key, required this.question, required this.shuffle, required this.onChanged});
  final PackQuestion question;
  final QuestionShuffle shuffle;
  final ValueChanged<QuestionResponse> onChanged;

  @override
  Widget build(BuildContext context) => switch (question) {
        ChoiceQuestion q => _ChoiceInput(q, shuffle, onChanged),
        InputQuestion q => _EntryInput(q, onChanged),
        TableQuestion q => _TableInput(q, onChanged),
        OrderQuestion q => _OrderInput(q, shuffle, onChanged),
        GroupQuestion q => _GroupInput(q, shuffle, onChanged),
        FillQuestion q => _FillInput(q, shuffle, onChanged),
      };
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.label, required this.text, required this.selected, required this.multiple, required this.onTap});
  final String label;
  final String text;
  final bool selected;
  final bool multiple;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final icon = multiple
        ? (selected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded)
        : (selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? checkpointSoftGreen : checkpointCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: selected ? checkpointGreen : checkpointBorder)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: selected ? checkpointGreen : checkpointMuted),
              const SizedBox(width: 10),
              Text('$label．', style: const TextStyle(fontWeight: FontWeight.w700)),
              Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ChoiceInput extends StatefulWidget {
  const _ChoiceInput(this.q, this.shuffle, this.onChanged);
  final ChoiceQuestion q;
  final QuestionShuffle shuffle;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_ChoiceInput> createState() => _ChoiceInputState();
}

class _ChoiceInputState extends State<_ChoiceInput> {
  final _selected = <int>{};
  @override
  Widget build(BuildContext context) {
    final order = widget.shuffle.order;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.q.multiple) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('当てはまるものをすべて選んでください', style: Theme.of(context).textTheme.bodySmall)),
      for (var pos = 0; pos < order.length; pos++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _OptionTile(
            label: optionLabel(pos),
            text: widget.q.options[order[pos]].text,
            selected: _selected.contains(order[pos]),
            multiple: widget.q.multiple,
            onTap: () {
              setState(() {
                final i = order[pos];
                if (widget.q.multiple) {
                  _selected.contains(i) ? _selected.remove(i) : _selected.add(i);
                } else {
                  _selected
                    ..clear()
                    ..add(i);
                }
              });
              widget.onChanged(ChoiceResponse(Set.of(_selected)));
            },
          ),
        ),
    ]);
  }
}

TextInputType _keyboardFor(AnswerSpec spec) =>
    spec is NumberAnswerSpec ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text;

class _EntryInput extends StatefulWidget {
  const _EntryInput(this.q, this.onChanged);
  final InputQuestion q;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_EntryInput> createState() => _EntryInputState();
}

class _EntryInputState extends State<_EntryInput> {
  late final List<TextEditingController> _controllers = [for (final _ in widget.q.blanks) TextEditingController()];
  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blanks = widget.q.blanks;
    return Column(children: [
      for (var i = 0; i < blanks.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _controllers[i],
            keyboardType: _keyboardFor(blanks[i]),
            textInputAction: i + 1 < blanks.length ? TextInputAction.next : TextInputAction.done,
            decoration: InputDecoration(
              labelText: blanks[i].label ?? (blanks.length > 1 ? '空欄${i + 1}' : '答え'),
              suffixText: blanks[i] is NumberAnswerSpec ? (blanks[i] as NumberAnswerSpec).unit : null,
            ),
            onChanged: (_) => widget.onChanged(EntryResponse([for (final c in _controllers) c.text])),
          ),
        ),
    ]);
  }
}

class _TableInput extends StatefulWidget {
  const _TableInput(this.q, this.onChanged);
  final TableQuestion q;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_TableInput> createState() => _TableInputState();
}

class _TableInputState extends State<_TableInput> {
  late final List<(int, int)> _positions = widget.q.entryPositions;
  late final List<String> _values = List.filled(_positions.length, '');
  late final Map<(int, int), TextEditingController> _controllers = {
    for (final p in _positions)
      if (widget.q.rows[p.$1][p.$2] is EntryCell) p: TextEditingController(),
  };

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _set(int index, String value) {
    _values[index] = value;
    widget.onChanged(TableResponse(List.of(_values)));
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.q;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: checkpointBorder),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: const BoxDecoration(color: checkpointSoftGreen),
            children: [for (final c in q.columns) _cellBox(Text(c, style: const TextStyle(fontWeight: FontWeight.w700)))],
          ),
          for (var r = 0; r < q.rows.length; r++)
            TableRow(children: [
              for (var c = 0; c < q.rows[r].length; c++) _cellBox(_cell(r, c)),
            ]),
        ],
      ),
    );
  }

  Widget _cell(int r, int c) {
    final cell = widget.q.rows[r][c];
    final index = _positions.indexOf((r, c));
    return switch (cell) {
      FixedCell(:final text) => Text(text),
      EntryCell(:final spec) => SizedBox(
          width: 130,
          child: TextField(
            controller: _controllers[(r, c)],
            keyboardType: _keyboardFor(spec),
            decoration: InputDecoration(isDense: true, hintText: '入力', suffixText: spec is NumberAnswerSpec ? spec.unit : null),
            onChanged: (v) => _set(index, v),
          ),
        ),
      SelectCell(:final choices) => DropdownButton<String>(
          value: _values[index].isEmpty ? null : _values[index],
          hint: const Text('選ぶ'),
          items: [for (final ch in choices) DropdownMenuItem(value: ch, child: Text(ch))],
          onChanged: (v) => setState(() => _set(index, v ?? '')),
        ),
    };
  }

  Widget _cellBox(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: child);
}

class _OrderInput extends StatefulWidget {
  const _OrderInput(this.q, this.shuffle, this.onChanged);
  final OrderQuestion q;
  final QuestionShuffle shuffle;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_OrderInput> createState() => _OrderInputState();
}

class _OrderInputState extends State<_OrderInput> {
  late final List<int> _order = List.of(widget.shuffle.order);

  void _move(int from, int to) {
    setState(() {
      final v = _order.removeAt(from);
      _order.insert(to, v);
    });
    widget.onChanged(OrderResponse(List.of(_order)));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('↑↓ で正しい順に並べてください（上が最初）', style: Theme.of(context).textTheme.bodySmall)),
        for (var pos = 0; pos < _order.length; pos++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Row(children: [
                Text('${pos + 1}', style: const TextStyle(fontWeight: FontWeight.w700, color: checkpointGreen)),
                const SizedBox(width: 12),
                Expanded(child: Text(widget.q.items[_order[pos]], style: Theme.of(context).textTheme.bodyLarge)),
                IconButton(tooltip: '上へ', icon: const Icon(Icons.arrow_upward_rounded), onPressed: pos == 0 ? null : () => _move(pos, pos - 1)),
                IconButton(tooltip: '下へ', icon: const Icon(Icons.arrow_downward_rounded), onPressed: pos == _order.length - 1 ? null : () => _move(pos, pos + 1)),
              ]),
            ),
          ),
      ]);
}

class _GroupInput extends StatefulWidget {
  const _GroupInput(this.q, this.shuffle, this.onChanged);
  final GroupQuestion q;
  final QuestionShuffle shuffle;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_GroupInput> createState() => _GroupInputState();
}

class _GroupInputState extends State<_GroupInput> {
  late final List<(String, int)> _items = groupItems(widget.q);
  late final List<int?> _assignment = List.filled(_items.length, null);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final i in widget.shuffle.order)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_items[i].$1, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var g = 0; g < widget.q.groups.length; g++)
                    ChoiceChip(
                      label: Text(widget.q.groups[g].name),
                      selected: _assignment[i] == g,
                      onSelected: (_) {
                        setState(() => _assignment[i] = g);
                        widget.onChanged(GroupResponse(List.of(_assignment)));
                      },
                    ),
                ]),
              ]),
            ),
          ),
      ]);
}

class _FillInput extends StatefulWidget {
  const _FillInput(this.q, this.shuffle, this.onChanged);
  final FillQuestion q;
  final QuestionShuffle shuffle;
  final ValueChanged<QuestionResponse> onChanged;
  @override
  State<_FillInput> createState() => _FillInputState();
}

class _FillInputState extends State<_FillInput> {
  late final List<int?> _tokens = List.filled(widget.q.blanks.length, null);

  @override
  Widget build(BuildContext context) {
    final pool = widget.q.wordPool;
    final used = _tokens.whereType<int>().toSet();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: checkpointBorder)),
        child: Text.rich(
          TextSpan(children: [
            for (final s in widget.q.segments)
              if (s.blankIndex == null)
                TextSpan(text: s.text)
              else
                TextSpan(
                  text: ' ［${s.blankIndex! + 1}：${_tokens[s.blankIndex!] == null ? '　　' : pool[_tokens[s.blankIndex!]!]}］ ',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: checkpointGreen),
                ),
          ]),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
      const SizedBox(height: 12),
      Text('語群', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final i in widget.shuffle.order)
          Chip(
            label: Text(pool[i], style: TextStyle(color: used.contains(i) ? checkpointMuted : checkpointInk, decoration: used.contains(i) ? TextDecoration.lineThrough : null)),
          ),
      ]),
      const SizedBox(height: 12),
      for (var b = 0; b < widget.q.blanks.length; b++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 64, child: Text('空欄${b + 1}', style: const TextStyle(fontWeight: FontWeight.w700))),
            Expanded(
              child: DropdownButton<int>(
                isExpanded: true,
                value: _tokens[b],
                hint: const Text('語を選ぶ'),
                items: [
                  for (final i in widget.shuffle.order)
                    DropdownMenuItem(value: i, enabled: !used.contains(i) || _tokens[b] == i, child: Text(pool[i], style: TextStyle(color: used.contains(i) && _tokens[b] != i ? checkpointMuted : null))),
                ],
                onChanged: (v) {
                  setState(() => _tokens[b] = v);
                  widget.onChanged(FillResponse(List.of(_tokens)));
                },
              ),
            ),
          ]),
        ),
    ]);
  }
}

// ---------------- 答え合わせ ----------------

const _okColor = checkpointOk;
const _ngColor = checkpointNg;
const _partColor = checkpointOrange;

Color outcomeColor(Outcome o) => switch (o) { Outcome.correct => _okColor, Outcome.partial => _partColor, Outcome.incorrect => _ngColor };

class AnswerReview extends StatelessWidget {
  const AnswerReview({super.key, required this.answered, required this.shuffle, this.number});
  final AnsweredQuestion answered;
  final QuestionShuffle shuffle;
  final int? number;

  @override
  Widget build(BuildContext context) {
    final a = answered;
    final color = outcomeColor(a.result.outcome);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: checkpointBorder)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(switch (a.result.outcome) { Outcome.correct => Icons.check_circle_rounded, Outcome.partial => Icons.adjust_rounded, Outcome.incorrect => Icons.cancel_rounded }, color: color),
          const SizedBox(width: 8),
          Text('${number == null ? '' : '問題$number　'}${a.result.outcome.label}', style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 16)),
        ]),
        const SizedBox(height: 8),
        Text(a.question.question, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 12),
        _detail(context),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('解説', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(a.question.explanation, style: Theme.of(context).textTheme.bodyMedium),
          ]),
        ),
      ]),
    );
  }

  Widget _mark(bool ok) => Icon(ok ? Icons.check_rounded : Icons.close_rounded, size: 18, color: ok ? _okColor : _ngColor);

  Widget _line(BuildContext context, String label, String value, {bool? ok}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (ok != null) ...[_mark(ok), const SizedBox(width: 6)],
          SizedBox(width: 92, child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(child: Text(value, style: Theme.of(context).textTheme.bodyMedium)),
        ]),
      );

  Widget _detail(BuildContext context) {
    final a = answered;
    final parts = a.result.parts;
    switch ((a.question, a.response)) {
      case (ChoiceQuestion q, ChoiceResponse r):
        final order = shuffle.order;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var pos = 0; pos < order.length; pos++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 24, child: q.options[order[pos]].correct ? const Icon(Icons.circle_outlined, size: 18, color: _okColor) : null),
                Text('${optionLabel(pos)}．', style: const TextStyle(fontWeight: FontWeight.w700)),
                Expanded(child: Text(q.options[order[pos]].text)),
                if (r.selected.contains(order[pos])) Text('  あなたの選択', style: TextStyle(fontSize: 12, color: q.options[order[pos]].correct ? _okColor : _ngColor, fontWeight: FontWeight.w700)),
              ]),
            ),
          if (q.multiple && !parts.every((p) => p))
            Text(_multipleSummary(q, r), style: Theme.of(context).textTheme.bodySmall),
          Text('○ が正解', style: Theme.of(context).textTheme.bodySmall),
        ]);
      case (InputQuestion q, EntryResponse r):
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < q.blanks.length; i++) ...[
            if (q.blanks.length > 1) Text(q.blanks[i].label ?? '空欄${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
            _line(context, 'あなたの答え', r.values[i].trim(), ok: parts[i]),
            _line(context, '正解', correctAnswerText(q.blanks[i])),
          ],
        ]);
      case (TableQuestion q, TableResponse r):
        final pos = q.entryPositions;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: checkpointBorder),
            children: [
              TableRow(decoration: const BoxDecoration(color: checkpointSoftGreen), children: [
                for (final c in q.columns) Padding(padding: const EdgeInsets.all(8), child: Text(c, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
              for (var row = 0; row < q.rows.length; row++)
                TableRow(children: [
                  for (var col = 0; col < q.rows[row].length; col++)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: () {
                        final cell = q.rows[row][col];
                        if (cell is FixedCell) return Text(cell.text);
                        final i = pos.indexOf((row, col));
                        final correct = switch (cell) {
                          EntryCell(:final spec) => correctAnswerText(spec),
                          SelectCell(:final answer) => answer,
                          FixedCell() => '',
                        };
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(mainAxisSize: MainAxisSize.min, children: [_mark(parts[i]), const SizedBox(width: 4), Text(r.values[i].trim())]),
                          if (!parts[i]) Text('正解：$correct', style: const TextStyle(fontSize: 12, color: _okColor, fontWeight: FontWeight.w700)),
                        ]);
                      }(),
                    ),
                ]),
            ],
          ),
        );
      case (OrderQuestion q, OrderResponse r):
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('あなたの並び', style: Theme.of(context).textTheme.bodySmall),
          for (var i = 0; i < r.order.length; i++)
            Row(children: [_mark(parts[i]), const SizedBox(width: 6), Text('${i + 1}. ${q.items[r.order[i]]}')]),
          const SizedBox(height: 8),
          Text('正しい順', style: Theme.of(context).textTheme.bodySmall),
          for (var i = 0; i < q.items.length; i++) Text('${i + 1}. ${q.items[i]}'),
        ]);
      case (GroupQuestion q, GroupResponse r):
        final items = groupItems(q);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final i in shuffle.order)
            _line(context, items[i].$1, parts[i] ? q.groups[items[i].$2].name : '${q.groups[r.assignment[i]!].name} → 正解：${q.groups[items[i].$2].name}', ok: parts[i]),
        ]);
      case (FillQuestion q, FillResponse r):
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var b = 0; b < q.blanks.length; b++)
            _line(context, '空欄${b + 1}', parts[b] ? q.blanks[b] : '${q.wordPool[r.tokens[b]!]} → 正解：${q.blanks[b]}', ok: parts[b]),
        ]);
      default:
        return const SizedBox.shrink();
    }
  }

  String _multipleSummary(ChoiceQuestion q, ChoiceResponse r) {
    final missing = [for (var i = 0; i < q.options.length; i++) if (q.options[i].correct && !r.selected.contains(i)) i].length;
    final extra = [for (final i in r.selected) if (!q.options[i].correct) i].length;
    return [if (missing > 0) '選び忘れ $missing個', if (extra > 0) '余分に選んだもの $extra個'].join('・');
  }
}

/// 正解・不正解の数を短く表す。
String resultSummary(Iterable<AnsweredQuestion> answered) {
  final list = answered.toList();
  final c = list.where((a) => a.result.outcome == Outcome.correct).length;
  return '${list.length}問中 $c問正解';
}

