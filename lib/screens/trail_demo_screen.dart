import 'dart:math';

import 'package:flutter/material.dart';

import '../journey.dart';
import '../widgets/journey_art.dart';

/// 開発用：ホームの山のアニメーションを架空のデータで試す画面（デバッグ版だけ、山の長押しで開く）。
/// 本物の記録には書き込まない。
class TrailDemoScreen extends StatefulWidget {
  const TrailDemoScreen({super.key});
  @override
  State<TrailDemoScreen> createState() => _TrailDemoScreenState();
}

class _TrailDemoScreenState extends State<TrailDemoScreen> {
  final _rand = Random(7);
  int total = 60;
  int today = 10;
  bool summit = true;
  late List<(int, int)> history = _randomHistory();

  List<(int, int)> _randomHistory() => List.generate(400, (_) => (_rand.nextInt(4) == 0 ? 0 : _rand.nextInt(8), _rand.nextInt(3) == 0 ? _rand.nextInt(4) : 0));

  Trail get trail {
    final start = DateTime(2026, 1, 1);
    final count = min(today, total) + 1;
    return Trail(
      start: start,
      totalDays: total,
      todayIndex: min(today, total),
      days: [for (var i = 0; i < count; i++) TrailDay(start.add(Duration(days: i)), history[i].$1, history[i].$2)],
      hasSummit: summit,
    );
  }

  void _bumpToday(int attempted, int flags) {
    final i = min(today, total);
    setState(() => history[i] = (history[i].$1 + attempted, history[i].$2 + flags));
  }

  @override
  Widget build(BuildContext context) {
    final t = trail;
    return Scaffold(
      appBar: AppBar(title: const Text('山のアニメーション（架空データ）')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          JourneyTrailView(key: const ValueKey('demo_trail'), trail: t),
          const SizedBox(height: 8),
          Text('今日：${t.todayIndex} 日目 / ${t.totalDays} 日　足あと ${t.today.attempted}　旗 ${t.today.checkpoints}'),
          Slider(
            value: today.toDouble(),
            max: total.toDouble(),
            divisions: total,
            label: '$today日目',
            onChanged: (v) => setState(() => today = v.round()),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(onPressed: today >= total ? null : () => setState(() => today++), child: const Text('1日進む')),
              OutlinedButton(onPressed: () => setState(() => today = min(total, today + 7)), child: const Text('1週間進む')),
              OutlinedButton(onPressed: () => setState(() => today = 0), child: const Text('ふもとへ')),
              FilledButton(onPressed: () => _bumpToday(1, 0), child: const Text('＋足あと（問題を解いた）')),
              FilledButton(onPressed: () => _bumpToday(0, 1), child: const Text('＋旗（チェックポイント）')),
              OutlinedButton(onPressed: () => setState(() => history = _randomHistory()), child: const Text('過去の記録を作り直す')),
              OutlinedButton(onPressed: () => setState(() => history = List.filled(400, (0, 0))), child: const Text('記録を空にする')),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 14, label: Text('14日')),
              ButtonSegment(value: 60, label: Text('60日')),
              ButtonSegment(value: 180, label: Text('180日')),
            ],
            selected: {total},
            onSelectionChanged: (v) => setState(() {
              total = v.first;
              today = min(today, total);
            }),
          ),
          SwitchListTile(title: const Text('試験日あり（山頂の旗）'), value: summit, onChanged: (v) => setState(() => summit = v)),
        ],
      ),
    );
  }
}
