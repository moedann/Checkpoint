import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_ui.dart';
import 'analytics_screen.dart';
import 'quiz_screen.dart';

/// 旅の記録（UI設計 v0.2 §5.4、D-2）。
///
/// 勉強（取り組んだ／理解できた）とチェックポイント（目的を決めて開いた回数）を分けて示す。
/// 時間切れで「戻る」を選んだ回数・延長した回数は、まだ端末に記録していないため出さない。
class JourneyRecordScreen extends StatefulWidget {
  const JourneyRecordScreen({super.key, required this.bridge, required this.snapshot, required this.onRefresh, this.now});
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final DateTime Function()? now;
  @override
  State<JourneyRecordScreen> createState() => _JourneyRecordScreenState();
}

class _JourneyRecordScreenState extends State<JourneyRecordScreen> {
  late Future<({int made, int extended})> checkpointWeek = _loadWeek();

  @override
  void didUpdateWidget(covariant JourneyRecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot) checkpointWeek = _loadWeek();
  }

  DateTime get _now => (widget.now ?? DateTime.now)();

  /// 今週、目的を決めて開いた回数と延長した回数（週が月をまたぐ時は2か月分を読む）。
  Future<({int made, int extended})> _loadWeek() async {
    final days = studyThisWeek(const [], _now).days;
    final months = {for (final d in days) (d.day.year, d.day.month)};
    var made = 0, extended = 0;
    for (final (y, m) in months) {
      final data = await widget.bridge.loadMonthlyDashboard(y, m);
      for (final d in data.daily) {
        if (days.any((w) => w.day.year == y && w.day.month == m && w.day.day == d.day)) {
          made += d.purposeCount;
          extended += d.extensionCount;
        }
      }
    }
    return (made: made, extended: extended);
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final s = widget.snapshot;
    final week = studyThisWeek(s.studyLog, _now);
    final retry = s.journeyQuestions.where((q) => q.isEnabled && q.lastCorrect == false).length;
    final peak = week.days.fold(0, (v, d) => d.attempted > v ? d.attempted : v);
    return Scaffold(
      appBar: AppBar(
        title: const Text('旅の記録'),
        actions: const [Padding(padding: EdgeInsets.only(right: 20), child: Center(child: Caption('今週')))],
      ),
      body: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            const Caption('勉強（開く時の1問・ホームからの1問）'),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BigNumber(label: '取り組んだ', value: week.attempted, color: c.ink),
                const SizedBox(width: 24),
                _BigNumber(label: '理解できた', value: week.understood, color: c.verm),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              label: [for (final d in week.days) '${weekdayLabel(d.day)} 取り組んだ${d.attempted} 理解できた${d.understood}'].join('、'),
              child: ExcludeSemantics(
                // 棒の欄だけ高さを決め、曜日の文字は文字の大きさに合わせて伸ばす（実機確認 2026-11-17：高さ固定で2px はみ出した）
                child: Column(
                  children: [
                    SizedBox(
                      height: 56,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final d in week.days)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: _Bar(height: peak == 0 ? 2 : 2 + 54 * d.attempted / peak, fill: d.attempted == 0 ? 0 : d.understood / d.attempted),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final d in week.days) Expanded(child: Caption(weekdayLabel(d.day), align: TextAlign.center)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            _Row(
              title: 'もう一度解きたい問題',
              value: '$retry',
              onTap: retry == 0
                  ? null
                  : () async {
                      await Navigator.push<void>(
                        context,
                        MaterialPageRoute(builder: (_) => QuizScreen(bridge: widget.bridge, initial: s, onlyRetry: true)),
                      );
                      await widget.onRefresh();
                    },
            ),
            const SizedBox(height: 12),
            const Caption('チェックポイント'),
            FutureBuilder<({int made, int extended})>(
              future: checkpointWeek,
              builder: (context, v) {
                String show(int Function(({int made, int extended})) pick) =>
                    v.hasData ? '${pick(v.data!)}回' : v.hasError ? '—' : '…';
                return Column(
                  children: [
                    _Row(title: '作った', value: show((w) => w.made)),
                    _Row(title: '戻ると選んだ', value: '${returnedThisWeek(s.returnedAt, _now)}回'),
                    _Row(title: '延長した', value: show((w) => w.extended)),
                  ],
                );
              },
            ),
            _Row(
              title: 'アプリごとの利用',
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => AnalyticsScreen(bridge: widget.bridge)),
              ),
            ),
            const SizedBox(height: 12),
            const Caption('作った＝目的を決めて開いた回数。戻ると選んだ＝時間切れで［達成した］か［脱線した］を選び、チェックポイントへ戻った回数（2026年11月15日以降の分）。'),
          ],
        ),
      ),
    );
  }
}

class _BigNumber extends StatelessWidget {
  const _BigNumber({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Caption(label),
      const SizedBox(height: 4),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: '$value', style: headline(34, color: color, height: 1)),
          TextSpan(text: ' 問', style: Theme.of(context).textTheme.bodyMedium),
        ]),
      ),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.height, required this.fill});
  final double height, fill;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Positioned.fill(child: ColoredBox(color: c.line)),
            FractionallySizedBox(heightFactor: fill.clamp(0, 1).toDouble(), widthFactor: 1, child: ColoredBox(color: c.verm)),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.value, this.onTap});
  final String title;
  final String? value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.hair))),
        child: Row(
          children: [
            Expanded(child: Text(title)),
            if (value != null) Text(value!, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (onTap != null) ...[const SizedBox(width: 8), const Caption('→')],
          ],
        ),
      ),
    );
  }
}
