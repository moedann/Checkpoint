import 'package:flutter/material.dart';

import '../bridge.dart';
import '../widgets/journey_ui.dart';

String formatExamDate(String ymd) {
  final d = DateTime.tryParse(ymd);
  return d == null ? '' : '${d.year}年${d.month}月${d.day}日';
}

String toYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// めざす検定と試験日を変える（設定・ホームから）。保存したら true。
Future<bool> showJourneyGoalEditor(BuildContext context, NanishiniBridge bridge, JourneyGoal current) async {
  final result = await showDialog<JourneyGoal>(
    context: context,
    builder: (_) => _JourneyGoalDialog(current: current),
  );
  if (result == null) return false;
  try {
    await bridge.setJourneyGoal(result);
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('保存できませんでした')));
    }
    return false;
  }
}

class _JourneyGoalDialog extends StatefulWidget {
  const _JourneyGoalDialog({required this.current});
  final JourneyGoal current;
  @override
  State<_JourneyGoalDialog> createState() => _JourneyGoalDialogState();
}

class _JourneyGoalDialogState extends State<_JourneyGoalDialog> {
  late final name = TextEditingController(text: widget.current.examName);
  late String date = widget.current.examDate;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('めざす検定'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExamFields(
            name: name,
            date: date,
            onDateChanged: (v) => setState(() => date = v),
            onNameChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('キャンセル')),
      TextButton(
        onPressed: name.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, JourneyGoal(examName: name.text.trim(), examDate: date)),
        child: const Text('保存'),
      ),
    ],
  );
}

/// 検定名と試験日（任意）の入力欄。初回（A-1）と設定で共有する。
class ExamFields extends StatelessWidget {
  const ExamFields({
    super.key,
    required this.name,
    required this.date,
    required this.onDateChanged,
    this.onNameChanged,
  });
  final TextEditingController name;
  final String date;
  final ValueChanged<String> onDateChanged;
  final ValueChanged<String>? onNameChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Caption('めざす検定・試験'),
      const SizedBox(height: 4),
      TextField(
        key: const ValueKey('exam_name_field'),
        controller: name,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onChanged: onNameChanged,
        style: Theme.of(context).textTheme.titleMedium,
        decoration: const InputDecoration(hintText: '例：基本情報技術者試験', counterText: ''),
      ),
      const SizedBox(height: 12),
      const Caption('試験日（任意）'),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              key: const ValueKey('exam_date_button'),
              style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.tryParse(date) ?? now.add(const Duration(days: 90)),
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: DateTime(now.year + 5),
                  helpText: '試験日',
                );
                if (picked != null) onDateChanged(toYmd(picked));
              },
              child: Text(date.isEmpty ? '日付を選ぶ' : formatExamDate(date)),
            ),
          ),
          if (date.isNotEmpty) TextButton(onPressed: () => onDateChanged(''), child: const Text('消す')),
        ],
      ),
    ],
  );
}
