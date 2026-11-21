import 'package:flutter/material.dart';
import '../bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_ui.dart';
import '../widgets/journey_ui.dart';
import 'journey_goal_editor.dart';
import 'management_screens.dart';

/// 設定（UI設計 v0.3 設定 rev3、D-056）。設定を開く人の用事から並びを決める：
/// 困っている時（状態カード：直す手順・一時停止・再開）→ 守るアプリ → 開いたときの流れ（1問→目的→時間が来たら）
/// → 試験 → データを消す・このアプリについて。説明文は置かない。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.bridge,
    required this.snapshot,
    required this.onRefresh,
  });
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  final Future<void> Function() onRefresh;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  bool _allApps = false;
  late Future<MonthlyDashboard> _month = _loadMonth();

  Future<MonthlyDashboard> _loadMonth() {
    final now = DateTime.now();
    return widget.bridge.loadMonthlyDashboard(now.year, now.month);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot) _month = _loadMonth();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await widget.onRefresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final c = JourneyColors.of(context);
    final p = s.permissionSummary;
    final steps = [
      _Step('他のアプリの上に表示', p.overlayEnabled, widget.bridge.openOverlaySettings),
      _Step(
        'ユーザー補助をオン',
        p.accessibilityEnabled,
        widget.bridge.openAccessibilitySettings,
      ),
      _Step(
        '通知を許可',
        p.timerNotificationsEnabled,
        widget.bridge.openNotificationSettings,
      ),
    ];
    final broken = steps.any((e) => !e.done);
    // 守っているアプリを先に。多い時は3つだけ見せる
    final apps = [
      ...s.targetApps.where((a) => a.enabled),
      ...s.targetApps.where((a) => !a.enabled),
    ];
    final shown = _allApps || apps.length <= 4 ? apps : apps.take(3).toList();
    final exam = s.journey;
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: FutureBuilder<MonthlyDashboard>(
        future: _month,
        builder: (context, month) {
          final m = month.data;
          final now = DateTime.now();
          final today = m?.daily.where((d) => d.day == now.day).firstOrNull;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              _StatusCard(
                snapshot: s,
                steps: broken ? steps : const [],
                checkpointsToday: today?.purposeCount,
                busy: _busy,
                onStep: (step) => _run(step.open),
                onPause:
                    () => showPauseSheet(
                      context,
                      widget.bridge,
                      onDone: widget.onRefresh,
                    ),
                onResume:
                    () => _run(() async {
                      if (!s.checkpointEnabled) {
                        await widget.bridge.setCheckpointEnabled(true);
                      }
                      if (s.pauseSummary.isPaused) {
                        await widget.bridge.resumeFeature();
                      }
                    }),
              ),
              const _Group('守るアプリ', right: '今月の使用'),
              _Card(
                children: [
                  if (s.targetApps.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('対応しているアプリが入っていません'),
                    ),
                  for (final app in shown)
                    _AppRow(
                      app: app,
                      usage:
                          m?.topByUsage
                              .where((u) => u.packageName == app.packageName)
                              .firstOrNull,
                      onChanged:
                          _busy
                              ? null
                              : (on) {
                                final ids =
                                    s.targetApps
                                        .where((a) => a.enabled)
                                        .map((a) => a.packageName)
                                        .toSet();
                                on
                                    ? ids.add(app.packageName)
                                    : ids.remove(app.packageName);
                                _run(
                                  () => widget.bridge.setEnabledTargetPackages(
                                    ids,
                                  ),
                                );
                              },
                    ),
                  if (shown.length < apps.length)
                    ListTile(
                      key: const ValueKey('settings_more_apps'),
                      title: Text(
                        'ほかに ${apps.length - shown.length}つ',
                        style: TextStyle(
                          color: c.teal,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      onTap: () => setState(() => _allApps = true),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _Card(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                    child: Column(
                      children: [
                        _FlowStep(
                          n: 1,
                          title: '1問',
                          child: SegmentedButton<ReviewFrequency>(
                            key: const ValueKey('settings_frequency'),
                            segments: const [
                              ButtonSegment(
                                value: ReviewFrequency.every,
                                label: Text('毎回'),
                              ),
                              ButtonSegment(
                                value: ReviewFrequency.every30Min,
                                label: Text('30分おき'),
                              ),
                              ButtonSegment(
                                value: ReviewFrequency.never,
                                label: Text('出さない'),
                              ),
                            ],
                            selected: {s.reviewFrequency},
                            showSelectedIcon: false,
                            onSelectionChanged:
                                _busy
                                    ? null
                                    : (v) => _run(
                                      () => widget.bridge.setReviewFrequency(
                                        v.first,
                                      ),
                                    ),
                          ),
                        ),
                        _FlowStep(
                          n: 2,
                          title: '目的',
                          editKey: const ValueKey('settings_purposes'),
                          onEdit:
                              () => _open(
                                PurposeManagementScreen(bridge: widget.bridge),
                              ),
                          child: _Chips(
                            s.purposeItems.map((e) => e.label).toList(),
                          ),
                        ),
                        _FlowStep(
                          n: 3,
                          title: '時間が来たら',
                          last: true,
                          editKey: const ValueKey('settings_checkpoints'),
                          onEdit:
                              () => _open(
                                ActivityManagementScreen(bridge: widget.bridge),
                              ),
                          child: _Chips(
                            s.activityCategories.map((e) => e.name).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Card(
                children: [
                  _Row(
                    key: const ValueKey('settings_exam'),
                    title: '目指す試験',
                    value:
                        !exam.hasExam
                            ? 'まだ決めていません'
                            : [
                              exam.examName,
                              if (exam.examDay != null)
                                '${exam.examDay!.month}月${exam.examDay!.day}日',
                            ].join('・'),
                    onTap: () async {
                      if (await showJourneyGoalEditor(
                        context,
                        widget.bridge,
                        exam,
                      )) {
                        await widget.onRefresh();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Card(
                children: [
                  _Row(
                    key: const ValueKey('settings_data'),
                    title: 'データを消す',
                    onTap:
                        () => _open(
                          DataPrivacyScreen(
                            bridge: widget.bridge,
                            summary: s.privacyConfiguration.summary,
                            onChanged: widget.onRefresh,
                          ),
                        ),
                  ),
                  _Row(
                    key: const ValueKey('settings_about'),
                    title: 'このアプリについて',
                    value: '版 ${s.versionName}',
                    onTap:
                        () => _open(
                          DiagnosticsScreen(bridge: widget.bridge, snapshot: s),
                        ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 一時停止のシート。設定の状態カードとホームの「✓ 動作中」から開く（D-054）。
Future<void> showPauseSheet(
  BuildContext context,
  NanishiniBridge bridge, {
  Future<void> Function()? onDone,
}) async {
  final now = DateTime.now();
  final untilMidnight = DateTime(
    now.year,
    now.month,
    now.day + 1,
  ).difference(now).inMinutes.clamp(1, 24 * 60);
  String at(int minutes) {
    final t = now.add(Duration(minutes: minutes));
    return '${t.hour}:${t.minute.toString().padLeft(2, '0')} に戻ります';
  }

  final picked = await showModalBottomSheet<Future<void> Function()>(
    context: context,
    builder:
        (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Text(
                    'どのくらい止めますか',
                    style: Theme.of(sheet).textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  key: const ValueKey('pause_15'),
                  title: const Text('15分'),
                  subtitle: Text(at(15)),
                  onTap:
                      () => Navigator.pop(
                        sheet,
                        () => bridge.pauseForMinutes(15),
                      ),
                ),
                ListTile(
                  key: const ValueKey('pause_60'),
                  title: const Text('1時間'),
                  subtitle: Text(at(60)),
                  onTap:
                      () => Navigator.pop(
                        sheet,
                        () => bridge.pauseForMinutes(60),
                      ),
                ),
                ListTile(
                  key: const ValueKey('pause_today'),
                  title: const Text('今日はもう止める'),
                  subtitle: const Text('0:00 に戻ります'),
                  onTap:
                      () => Navigator.pop(
                        sheet,
                        () => bridge.pauseForMinutes(untilMidnight),
                      ),
                ),
                ListTile(
                  key: const ValueKey('pause_off'),
                  title: const Text('ずっと止める'),
                  subtitle: const Text('自分で再開するまで止めます'),
                  onTap:
                      () => Navigator.pop(
                        sheet,
                        () => bridge.setCheckpointEnabled(false),
                      ),
                ),
              ],
            ),
          ),
        ),
  );
  if (picked == null) return;
  try {
    await picked();
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
    }
  }
  await onDone?.call();
}

class _Step {
  const _Step(this.label, this.done, this.open);
  final String label;
  final bool done;
  final Future<void> Function() open;
}

/// 一番上のカード。動いていない時は直す手順を並べ、止めている時は再開、守っている時は一時停止。
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.snapshot,
    required this.steps,
    required this.checkpointsToday,
    required this.busy,
    required this.onStep,
    required this.onPause,
    required this.onResume,
  });
  final AppSnapshot snapshot;
  final List<_Step> steps;
  final int? checkpointsToday;
  final bool busy;
  final ValueChanged<_Step> onStep;
  final VoidCallback onPause, onResume;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final broken = steps.isNotEmpty;
    final off = !snapshot.checkpointEnabled;
    final paused = snapshot.pauseSummary.isPaused;
    final active = !broken && !off && !paused;
    final n = checkpointsToday;
    final accent =
        broken
            ? c.verm
            : active
            ? c.moss
            : c.line;
    final title =
        broken
            ? 'アプリを見張れていません'
            : off
            ? '止めています'
            : paused
            ? snapshot.pauseSummary.description
            : '守っています';
    final sub =
        broken
            ? '上から順に押して戻します'
            : active && n != null
            ? '今日 チェックポイント $n回'
            : '';
    return Container(
      key: ValueKey(broken ? 'settings_fix' : 'settings_status'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: broken ? Color.lerp(c.card, c.verm, .1) : c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: broken ? c.verm.withValues(alpha: .4) : c.hair,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: accent.withValues(alpha: .18),
                child: Icon(
                  broken
                      ? Icons.priority_high_rounded
                      : active
                      ? Icons.check_rounded
                      : Icons.pause_rounded,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: headline(18, color: c.ink)),
                    if (sub.isNotEmpty) Caption(sub),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (broken)
            for (final step in steps)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Material(
                  color: c.card,
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    dense: true,
                    title: Text(
                      step.done ? '✓ ${step.label}' : step.label,
                      style: TextStyle(
                        fontSize: 14,
                        color: step.done ? c.moss : c.ink,
                      ),
                    ),
                    trailing:
                        step.done
                            ? Text('済', style: TextStyle(color: c.moss))
                            : Text(
                              '開く ›',
                              style: TextStyle(
                                color: c.verm,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    onTap: step.done || busy ? null : () => onStep(step),
                  ),
                ),
              )
          else if (active)
            FilledButton.tonal(
              key: const ValueKey('settings_pause'),
              onPressed: busy ? null : onPause,
              child: const Text('一時停止'),
            )
          else
            FilledButton(
              key: const ValueKey('settings_resume'),
              onPressed: busy ? null : onResume,
              child: const Text('再開する'),
            ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, {this.right});
  final String title;
  final String? right;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: TextStyle(color: c.muted, fontSize: 13)),
          ),
          if (right != null)
            Text(right!, style: TextStyle(color: c.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(height: 1, thickness: 1, color: c.paper),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, this.value, required this.onTap});
  final String title;
  final String? value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      title: Text(title, style: const TextStyle(fontSize: 15)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                value!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: c.muted),
              ),
            ),
          Icon(Icons.chevron_right_rounded, color: c.muted),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// 開いたときの流れの1段。番号・名前・［編集］と、その段の中身。段の間は点線でつなぐ。
class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.n,
    required this.title,
    required this.child,
    this.onEdit,
    this.editKey,
    this.last = false,
  });
  final int n;
  final String title;
  final Widget child;
  final VoidCallback? onEdit;
  final Key? editKey;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 13,
            top: 42,
            bottom: 0,
            child: Container(width: 2, color: c.hair),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: CircleAvatar(
                radius: 14,
                backgroundColor: c.sand,
                child: Text('$n', style: headline(12, color: c.ink)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 6, bottom: last ? 6 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (onEdit != null)
                          TextButton(
                            key: editKey,
                            onPressed: onEdit,
                            child: const Text('編集'),
                          ),
                      ],
                    ),
                    if (onEdit == null) const SizedBox(height: 6),
                    child,
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips(this.names);
  final List<String> names;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    if (names.isEmpty) return Caption('まだありません');
    final shown = names.take(6).toList();
    Widget chip(String s) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.hair),
      ),
      child: Text(s, style: TextStyle(fontSize: 12.5, color: c.ink)),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final s in shown) chip(s),
        if (names.length > shown.length)
          chip('ほか${names.length - shown.length}つ'),
      ],
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({
    required this.app,
    required this.usage,
    required this.onChanged,
  });
  final TargetApp app;
  final AppUsage? usage;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final u = usage;
    final sub =
        !app.enabled
            ? '守っていない'
            : u == null || u.usageSeconds == 0
            ? '今月 0分'
            : '今月 ${formatUsage(u.usageSeconds)}・${u.launchCount}回';
    return SwitchListTile(
      key: ValueKey('app_${app.packageName}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child:
            app.iconBytes == null
                ? const SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(Icons.apps_rounded),
                )
                : Image.memory(app.iconBytes!, width: 34, height: 34),
      ),
      title: Text(app.label, style: const TextStyle(fontSize: 15)),
      subtitle: Text(
        sub,
        style: TextStyle(
          fontSize: 12.5,
          color: JourneyColors.of(context).muted,
        ),
      ),
      value: app.enabled,
      onChanged: onChanged,
    );
  }
}

String formatUsage(int seconds) {
  final m = seconds ~/ 60;
  if (m < 60) return '$m分';
  return m % 60 == 0 ? '${m ~/ 60}時間' : '${m ~/ 60}時間${m % 60}分';
}

/// データとプライバシー（1段下）。
class DataPrivacyScreen extends StatelessWidget {
  const DataPrivacyScreen({
    super.key,
    required this.bridge,
    required this.summary,
    required this.onChanged,
  });
  final NanishiniBridge bridge;
  final String summary;
  final Future<void> Function() onChanged;

  Future<void> _delete(
    BuildContext context,
    String title,
    String done,
    Future<void> Function() action,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (d) => AlertDialog(
            title: Text(title),
            content: const Text('この操作は元に戻せません。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('削除する'),
              ),
            ],
          ),
    );
    if (ok != true) return;
    await action();
    await onChanged();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('データとプライバシー')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(summary, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 12),
              const Text('保存期間：無期限（端末内のみ）'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          key: const ValueKey('delete_history'),
          onPressed:
              () => _delete(
                context,
                '利用履歴をすべて削除しますか？',
                '利用履歴を削除しました',
                bridge.deleteUsageHistory,
              ),
          child: const Text('利用履歴を削除'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('delete_all'),
          onPressed:
              () => _delete(
                context,
                '設定を含む全データを削除しますか？',
                '全データを削除しました',
                bridge.deleteAllData,
              ),
          child: const Text('すべてのデータを削除'),
        ),
      ],
    ),
  );
}

class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({
    super.key,
    required this.bridge,
    required this.snapshot,
  });
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final p = snapshot.permissionSummary;
    return Scaffold(
      appBar: AppBar(title: const Text('動作診断')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppSectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _DiagnosticRow(
                  'アクセシビリティ',
                  p.accessibilityEnabled ? '有効' : '設定が必要',
                  onTap: bridge.openAccessibilitySettings,
                ),
                _DiagnosticRow(
                  'オーバーレイ',
                  p.overlayEnabled ? '有効' : '設定が必要',
                  onTap: bridge.openOverlaySettings,
                ),
                _DiagnosticRow(
                  '通知',
                  p.timerNotificationsEnabled ? '有効' : '設定が必要',
                  onTap:
                      p.timerNotificationsEnabled
                          ? bridge.openNotificationSettings
                          : bridge.requestNotificationPermission,
                ),
                _DiagnosticRow('Live Update', switch (p.liveUpdateStatus) {
                  'AVAILABLE' => '利用可能',
                  'USER_DISABLED' => 'ユーザー設定で無効',
                  _ => '利用不可',
                }),
                _DiagnosticRow('サービス', p.serviceRunning ? '稼働中' : '停止中'),
                _DiagnosticRow(
                  '最後に検知したアプリ',
                  p.lastDetectedApp.isEmpty ? '未検知' : p.lastDetectedApp,
                ),
                _DiagnosticRow('除外判定', p.exclusionStatus, last: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  const _DiagnosticRow(this.label, this.value, {this.onTap, this.last = false});
  final String label, value;
  final Future<void> Function()? onTap;
  final bool last;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        title: Text(label),
        subtitle: Text(value),
        trailing:
            onTap == null
                ? null
                : const Icon(Icons.open_in_new_rounded, size: 18),
        onTap: onTap == null ? null : () => onTap!(),
      ),
      if (!last) const Divider(height: 1, indent: 16),
    ],
  );
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key, required this.summary});
  final String summary;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('プライバシー')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppSectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                color: JourneyColors.of(context).verm,
                size: 38,
              ),
              const SizedBox(height: 16),
              Text(summary, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 16),
              const Text('保存期間：無期限（端末内のみ）'),
            ],
          ),
        ),
      ],
    ),
  );
}
