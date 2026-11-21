import 'package:flutter/material.dart';
import '../bridge.dart';
import '../theme/app_theme.dart';
import '../validation.dart';
import '../widgets/journey_ui.dart';

/// 目的の候補（設定 rev3 の［編集］、D-056）。開いた時に出る順に、分類ごとに並べる。
/// 並べ替え（つまみをドラッグ）・削除（×）・名前の変更（行を押す）・追加（下の入力欄）をこの画面だけで行う。
class PurposeManagementScreen extends StatelessWidget {
  const PurposeManagementScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;

  @override
  Widget build(BuildContext context) => _CandidateScreen(
    bridge: bridge,
    title: '目的',
    hint: '新しい目的',
    sections: (s) => [
      for (final c in [...s.purposeCategories]..sort((a, b) => a.displayOrder.compareTo(b.displayOrder)))
        _Section(c.id, c.name, [
          for (final p in s.purposeItems.where((p) => p.categoryId == c.id)) _Item(p.id, p.label, p.isDefault),
        ]),
    ],
    validate: (v) => validatePurposeItemLabel(v).errorMessage,
    add: (label, sectionId) => bridge.addPurposeItem(PurposeItemDraft(label: label, categoryId: sectionId!)),
    rename: (s, id, label) {
      final item = s.purposeItems.firstWhere((p) => p.id == id);
      return bridge.updatePurposeItem(item.copyWith(label: label));
    },
    delete: bridge.deletePurposeItem,
    saveOrder: bridge.setPurposeOrder,
  );
}

/// 時間が来たら戻る場所の候補（設定 rev3 の［編集］、D-056）。
class ActivityManagementScreen extends StatelessWidget {
  const ActivityManagementScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;

  @override
  Widget build(BuildContext context) => _CandidateScreen(
    bridge: bridge,
    title: '時間が来たら',
    hint: '新しい戻る場所',
    sections: (s) => [
      _Section(null, null, [
        for (final a in [...s.activityCategories]..sort((a, b) => a.displayOrder.compareTo(b.displayOrder))) _Item(a.id, a.name, a.isDefault),
      ]),
    ],
    validate: (v) => validateActivityCategoryName(v).errorMessage,
    add: (name, _) => bridge.addActivityCategory(ActivityCategoryDraft(name: name)),
    rename: (s, id, name) {
      final item = s.activityCategories.firstWhere((a) => a.id == id);
      return bridge.updateActivityCategory(item.copyWith(name: name));
    },
    delete: bridge.deleteActivityCategory,
    saveOrder: bridge.setActivityOrder,
  );
}

class _Item {
  const _Item(this.id, this.label, this.locked);
  final String id, label;

  /// 初期の候補は名前を変えたり消したりできない（並べ替えはできる）。
  final bool locked;
}

class _Section {
  _Section(this.id, this.name, this.items);
  final String? id, name;
  final List<_Item> items;
}

class _CandidateScreen extends StatefulWidget {
  const _CandidateScreen({
    required this.bridge,
    required this.title,
    required this.hint,
    required this.sections,
    required this.validate,
    required this.add,
    required this.rename,
    required this.delete,
    required this.saveOrder,
  });
  final NanishiniBridge bridge;
  final String title, hint;
  final List<_Section> Function(AppSnapshot) sections;
  final String? Function(String) validate;
  final Future<void> Function(String label, String? sectionId) add;
  final Future<void> Function(AppSnapshot s, String id, String label) rename;
  final Future<void> Function(String id) delete;
  final Future<void> Function(List<String> ids) saveOrder;
  @override
  State<_CandidateScreen> createState() => _CandidateScreenState();
}

class _CandidateScreenState extends State<_CandidateScreen> {
  AppSnapshot? _snapshot;
  List<_Section> _sections = [];
  Object? _error;
  bool _busy = false;
  String? _addTo;
  final _input = TextEditingController();
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await widget.bridge.loadSnapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = s;
        _sections = widget.sections(s);
        _addTo ??= _sections.isEmpty ? null : _sections.first.id;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
      }
    } finally {
      await _load();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reorder(_Section section, int from, int to) {
    setState(() {
      final item = section.items.removeAt(from);
      section.items.insert(to, item);
    });
    _run(() => widget.saveOrder([for (final s in _sections) for (final i in s.items) i.id]));
  }

  Future<void> _rename(_Item item) async {
    final controller = TextEditingController(text: item.label);
    final value = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('名前を変える'),
        content: TextField(controller: controller, autofocus: true, onSubmitted: (v) => Navigator.pop(d, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('キャンセル')),
          FilledButton(onPressed: () => Navigator.pop(d, controller.text), child: const Text('変える')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim() == item.label) return;
    final error = widget.validate(value);
    if (error != null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    await _run(() => widget.rename(_snapshot!, item.id, value.trim()));
  }

  Future<void> _add() async {
    final value = _input.text;
    final error = widget.validate(value);
    if (error != null) {
      setState(() => _inputError = error);
      return;
    }
    setState(() => _inputError = null);
    _input.clear();
    await _run(() => widget.add(value.trim(), _addTo));
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _error != null
          ? Center(child: OutlinedButton(onPressed: _load, child: const Text('読み込み直す')))
          : _snapshot == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Caption('この順で出ます')),
                    for (final section in _sections) ...[
                      if (section.name != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                          child: Text(section.name!, style: TextStyle(fontSize: 13, color: c.muted)),
                        ),
                      if (section.items.isEmpty)
                        Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 6), child: Caption('まだありません')),
                      ReorderableListView.builder(
                        key: PageStorageKey('section_${section.id}'),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: section.items.length,
                        onReorderItem: (from, to) => _reorder(section, from, to),
                        itemBuilder: (context, i) {
                          final item = section.items[i];
                          return Padding(
                            key: ValueKey(item.id),
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Material(
                              color: c.card,
                              borderRadius: BorderRadius.circular(14),
                              child: ListTile(
                                contentPadding: const EdgeInsets.only(left: 4, right: 4),
                                leading: ReorderableDragStartListener(
                                  index: i,
                                  child: Semantics(
                                    label: '${item.label}を並べ替える',
                                    child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_indicator_rounded, color: c.hair)),
                                  ),
                                ),
                                title: Text(item.label, style: const TextStyle(fontSize: 15)),
                                onTap: item.locked || _busy ? null : () => _rename(item),
                                trailing: item.locked
                                    ? null
                                    : IconButton(
                                        key: ValueKey('delete_${item.id}'),
                                        tooltip: '${item.label}を消す',
                                        icon: Icon(Icons.close_rounded, color: c.muted),
                                        onPressed: _busy ? null : () => _run(() => widget.delete(item.id)),
                                      ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (_sections.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final s in _sections)
                              ChoiceChip(
                                label: Text(s.name ?? ''),
                                selected: _addTo == s.id,
                                showCheckmark: false,
                                onSelected: (_) => setState(() => _addTo = s.id),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('candidate_input'),
                            controller: _input,
                            decoration: InputDecoration(hintText: widget.hint, errorText: _inputError),
                            onSubmitted: (_) => _add(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(key: const ValueKey('candidate_add'), onPressed: _busy ? null : _add, child: const Text('足す')),
                      ],
                    ),
                  ],
                ),
    );
  }
}
