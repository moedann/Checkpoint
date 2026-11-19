import 'package:flutter/material.dart';
import '../bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_ui.dart';
import '../widgets/journey_ui.dart';
import 'management_screens.dart';

/// 設定（UI設計 v0.3 §6、D-054）。Digital Wellbeing・Android の設定アプリと同じ並び：
/// 状態のカード（一時停止）→ 守るアプリ（アイコンと切替）→ 開く前 → その他。
/// めざす検定・試験日はホームと本棚、使う問題集は本棚で変える（D-050）。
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final p = s.permissionSummary;
    final missing = [
      if (!p.accessibilityEnabled) 'ユーザー補助',
      if (!p.overlayEnabled) '他のアプリの上に表示',
      if (!p.timerNotificationsEnabled) '通知',
    ];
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
              if (missing.isNotEmpty) ...[
                _FixCard(
                  key: const ValueKey('settings_fix'),
                  text: '${missing.join('・')}が切れています',
                  onFix: () => _open(DiagnosticsScreen(bridge: widget.bridge, snapshot: s)),
                ),
                const SizedBox(height: 12),
              ],
              _StatusCard(
                snapshot: s,
                checkpointsToday: today?.purposeCount,
                busy: _busy,
                onPause: () => showPauseSheet(context, widget.bridge, onDone: widget.onRefresh),
                onResume: () => _run(() async {
                  if (!s.checkpointEnabled) await widget.bridge.setCheckpointEnabled(true);
                  if (s.pauseSummary.isPaused) await widget.bridge.resumeFeature();
                }),
              ),
              const _Group('守るアプリ'),
              _ListCard(
                children: [
                  if (s.targetApps.isEmpty)
                    const Padding(padding: EdgeInsets.all(16), child: Text('対応しているアプリが入っていません')),
                  for (final app in s.targetApps)
                    _AppRow(
                      app: app,
                      usage: m?.topByUsage.where((u) => u.packageName == app.packageName).firstOrNull,
                      onChanged: _busy
                          ? null
                          : (on) {
                              final ids = s.targetApps.where((a) => a.enabled).map((a) => a.packageName).toSet();
                              on ? ids.add(app.packageName) : ids.remove(app.packageName);
                              _run(() => widget.bridge.setEnabledTargetPackages(ids));
                            },
                    ),
                ],
              ),
              const _Group('開く前'),
              _ListCard(
                children: [
                  _Row(
                    icon: Icons.quiz_outlined,
                    color: JourneyColors.of(context).verm,
                    title: '1問を出す',
                    value: switch (s.reviewFrequency) {
                      ReviewFrequency.every => '開くたびに1問',
                      ReviewFrequency.every30Min => '続けて開く時は出さない',
                      ReviewFrequency.never => '目的と時間だけ決める',
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: SegmentedButton<ReviewFrequency>(
                      key: const ValueKey('settings_frequency'),
                      segments: const [
                        ButtonSegment(value: ReviewFrequency.every, label: Text('毎回')),
                        ButtonSegment(value: ReviewFrequency.every30Min, label: Text('30分に1回')),
                        ButtonSegment(value: ReviewFrequency.never, label: Text('出さない')),
                      ],
                      selected: {s.reviewFrequency},
                      showSelectedIcon: false,
                      onSelectionChanged: _busy ? null : (v) => _run(() => widget.bridge.setReviewFrequency(v.first)),
                    ),
                  ),
                  _Row(
                    key: const ValueKey('settings_purposes'),
                    icon: Icons.schedule_rounded,
                    color: JourneyColors.of(context).teal,
                    title: '目的の候補',
                    value: s.purposeItems.isEmpty ? 'まだありません' : _names(s.purposeItems.map((e) => e.label)),
                    onTap: () => _open(PurposeManagementScreen(bridge: widget.bridge)),
                  ),
                  _Row(
                    key: const ValueKey('settings_checkpoints'),
                    icon: Icons.flag_outlined,
                    color: JourneyColors.of(context).moss,
                    title: '戻る場所（チェックポイント）の候補',
                    value: s.activityCategories.isEmpty ? 'まだありません' : _names(s.activityCategories.map((e) => e.name)),
                    onTap: () => _open(ActivityManagementScreen(bridge: widget.bridge)),
                  ),
                ],
              ),
              const _Group('その他'),
              _ListCard(
                children: [
                  _Row(
                    key: const ValueKey('settings_permissions'),
                    icon: Icons.verified_user_outlined,
                    color: JourneyColors.of(context).moss,
                    title: '許可と動作',
                    value: missing.isEmpty ? 'すべて有効' : '${missing.length}つ 設定が必要',
                    warning: missing.isNotEmpty,
                    onTap: () => _open(DiagnosticsScreen(bridge: widget.bridge, snapshot: s)),
                  ),
                  _Row(
                    key: const ValueKey('settings_data'),
                    icon: Icons.lock_outline_rounded,
                    color: const Color(0xFF5B5470),
                    title: 'データとプライバシー',
                    value: '履歴の削除・すべてのデータの削除',
                    onTap: () => _open(DataPrivacyScreen(bridge: widget.bridge, summary: s.privacyConfiguration.summary, onChanged: widget.onRefresh)),
                  ),
                  _Row(
                    icon: Icons.info_outline_rounded,
                    color: JourneyColors.of(context).line,
                    title: 'このアプリについて',
                    value: '版 ${s.versionName}',
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _names(Iterable<String> names) {
    final list = names.toList();
    if (list.length <= 3) return list.join('・');
    return '${list.take(3).join('・')} ほか${list.length - 3}つ';
  }
}

/// 一時停止のシート。設定の状態カードとホームの「✓ 動作中」から開く（D-054）。
Future<void> showPauseSheet(BuildContext context, NanishiniBridge bridge, {Future<void> Function()? onDone}) async {
  final now = DateTime.now();
  final untilMidnight = DateTime(now.year, now.month, now.day + 1).difference(now).inMinutes.clamp(1, 24 * 60);
  String at(int minutes) {
    final t = now.add(Duration(minutes: minutes));
    return '${t.hour}:${t.minute.toString().padLeft(2, '0')} に戻ります';
  }

  final picked = await showModalBottomSheet<Future<void> Function()>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 8), child: Text('どのくらい止めますか', style: Theme.of(sheet).textTheme.titleMedium)),
            ListTile(key: const ValueKey('pause_15'), title: const Text('15分'), subtitle: Text(at(15)), onTap: () => Navigator.pop(sheet, () => bridge.pauseForMinutes(15))),
            ListTile(key: const ValueKey('pause_60'), title: const Text('1時間'), subtitle: Text(at(60)), onTap: () => Navigator.pop(sheet, () => bridge.pauseForMinutes(60))),
            ListTile(key: const ValueKey('pause_today'), title: const Text('今日はもう止める'), subtitle: const Text('0:00 に戻ります'), onTap: () => Navigator.pop(sheet, () => bridge.pauseForMinutes(untilMidnight))),
            ListTile(key: const ValueKey('pause_off'), title: const Text('ずっと止める'), subtitle: const Text('自分で再開するまで止めます'), onTap: () => Navigator.pop(sheet, () => bridge.setCheckpointEnabled(false))),
          ],
        ),
      ),
    ),
  );
  if (picked == null) return;
  try {
    await picked();
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
  }
  await onDone?.call();
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.snapshot, required this.checkpointsToday, required this.busy, required this.onPause, required this.onResume});
  final AppSnapshot snapshot;
  final int? checkpointsToday;
  final bool busy;
  final VoidCallback onPause, onResume;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final off = !snapshot.checkpointEnabled;
    final paused = snapshot.pauseSummary.isPaused;
    final active = !off && !paused;
    final n = checkpointsToday;
    return Container(
      key: const ValueKey('settings_status'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.hair)),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: active ? 1 : 0,
                    strokeWidth: 7,
                    backgroundColor: c.sand,
                    color: c.moss,
                  ),
                ),
                Text(n == null ? '' : '$n', style: headline(18, color: c.ink)),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(off ? '止めています' : paused ? snapshot.pauseSummary.description : '守っています', style: headline(19, color: c.ink)),
                Caption(n == null ? '' : '今日、目的を決めて開いた $n回'),
                const SizedBox(height: 6),
                active
                    ? FilledButton.tonal(key: const ValueKey('settings_pause'), onPressed: busy ? null : onPause, child: const Text('一時停止'))
                    : FilledButton(key: const ValueKey('settings_resume'), onPressed: busy ? null : onResume, child: const Text('再開する')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FixCard extends StatelessWidget {
  const _FixCard({super.key, required this.text, required this.onFix});
  final String text;
  final VoidCallback onFix;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      decoration: BoxDecoration(color: c.sand, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Expanded(child: Text(text, style: TextStyle(color: c.ink, fontWeight: FontWeight.w700))),
          TextButton(onPressed: onFix, child: const Text('直す')),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 18, 6, 6),
    child: Text(title, style: TextStyle(color: JourneyColors.of(context).verm, fontWeight: FontWeight.w700, fontSize: 13)),
  );
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.children});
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
            // 「1問を出す」の行とその下の3択の間には線を引かない（ひとまとまり）。
            if (i < children.length - 1 && children[i + 1] is! Padding) Divider(height: 1, thickness: 1, color: c.paper),
          ],
        ],
      ),
    );
  }
}

/// 色付きの丸いアイコン＋名前＋今の値（Android の設定アプリと同じ形）。
class _Row extends StatelessWidget {
  const _Row({super.key, required this.icon, required this.color, required this.title, required this.value, this.onTap, this.warning = false});
  final IconData icon;
  final Color color;
  final String title, value;
  final VoidCallback? onTap;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: CircleAvatar(radius: 17, backgroundColor: color, child: Icon(icon, size: 18, color: Colors.white)),
      title: Text(title, style: const TextStyle(fontSize: 15)),
      subtitle: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: warning ? c.verm : c.muted, fontWeight: warning ? FontWeight.w700 : null)),
      trailing: onTap == null ? null : Icon(Icons.chevron_right_rounded, color: c.muted),
      onTap: onTap,
    );
  }
}

class _AppRow extends StatelessWidget {
  const _AppRow({required this.app, required this.usage, required this.onChanged});
  final TargetApp app;
  final AppUsage? usage;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final u = usage;
    final sub = !app.enabled
        ? '守っていない'
        : u == null || u.usageSeconds == 0
            ? '今月 0分'
            : '今月 ${formatUsage(u.usageSeconds)}・${u.launchCount}回';
    return SwitchListTile(
      key: ValueKey('app_${app.packageName}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: app.iconBytes == null ? const SizedBox(width: 34, height: 34, child: Icon(Icons.apps_rounded)) : Image.memory(app.iconBytes!, width: 34, height: 34),
      ),
      title: Text(app.label, style: const TextStyle(fontSize: 15)),
      subtitle: Text(sub, style: TextStyle(fontSize: 12.5, color: JourneyColors.of(context).muted)),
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
  const DataPrivacyScreen({super.key, required this.bridge, required this.summary, required this.onChanged});
  final NanishiniBridge bridge;
  final String summary;
  final Future<void> Function() onChanged;

  Future<void> _delete(BuildContext context, String title, String done, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: const Text('この操作は元に戻せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('キャンセル')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('削除する')),
        ],
      ),
    );
    if (ok != true) return;
    await action();
    await onChanged();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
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
          onPressed: () => _delete(context, '利用履歴をすべて削除しますか？', '利用履歴を削除しました', bridge.deleteUsageHistory),
          child: const Text('利用履歴を削除'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('delete_all'),
          onPressed: () => _delete(context, '設定を含む全データを削除しますか？', '全データを削除しました', bridge.deleteAllData),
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
              Icon(Icons.shield_outlined, color: JourneyColors.of(context).verm, size: 38),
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
