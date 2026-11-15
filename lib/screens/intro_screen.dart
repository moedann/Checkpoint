import 'package:flutter/material.dart';

import '../bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'journey_goal_editor.dart';

/// はじめる（UI設計 v0.2 §5.1、A-1・A-2）。
///
/// めざす検定（必須）と試験日（任意）を決め、続いて許可の用途を事実だけで示す。
/// 画面の文言には山・登るなどの比喩を使わない。
class IntroScreen extends StatefulWidget {
  const IntroScreen({
    super.key,
    required this.bridge,
    required this.permissions,
    required this.onAccepted,
    this.journey = const JourneyGoal(),
  });
  final NanishiniBridge bridge;
  final PermissionSummary permissions;
  final Future<void> Function() onAccepted;
  final JourneyGoal journey;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  late final name = TextEditingController(text: widget.journey.examName);
  late String date = widget.journey.examDate;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final permissions = widget.permissions;
    final bridge = widget.bridge;
    try {
      // 設定画面へ移ると画面が作り直されるため、入力した検定は先に保存する。
      await bridge.setJourneyGoal(JourneyGoal(examName: name.text.trim(), examDate: date));
      if (!permissions.accessibilityEnabled) {
        await bridge.openAccessibilitySettings();
        return;
      }
      if (!permissions.overlayEnabled) {
        await bridge.openOverlaySettings();
        return;
      }
      if (!permissions.timerNotificationsEnabled) {
        await bridge.requestNotificationPermission();
        return;
      }
      await bridge.acceptIntro();
      await widget.onAccepted();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('設定を完了できませんでした。もう一度お試しください。')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final permissions = widget.permissions;
    final completed = [
      permissions.accessibilityEnabled,
      permissions.overlayEnabled,
      permissions.timerNotificationsEnabled,
    ].where((value) => value).length;
    final hasExam = name.text.trim().isNotEmpty;
    final button = !permissions.accessibilityEnabled
        ? '同意して起動検知を設定する'
        : !permissions.overlayEnabled
        ? '確認画面の表示を設定する'
        : !permissions.timerNotificationsEnabled
        ? 'タイマー通知を設定する'
        : 'これではじめる';
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              children: [
                Row(
                  children: [
                    const PeakMark(width: 40),
                    const SizedBox(width: 10),
                    Text('チェックポイント', style: headline(17, color: c.ink)),
                  ],
                ),
                const SizedBox(height: 16),
                Semantics(header: true, child: Text('何の合格を\nめざしますか？', style: headline(30, color: c.ink))),
                const SizedBox(height: 8),
                Text(
                  'スマホを開こうとした瞬間を、その勉強の1問にします。開く時は目的と時間を決め、時間が来たら勉強に戻れます。',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                ExamFields(
                  name: name,
                  date: date,
                  onDateChanged: (v) => setState(() => date = v),
                  onNameChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                const Caption('問題集はあとから「問題集」タブで追加できます。'),
                const SizedBox(height: 28),
                Semantics(header: true, child: Text('はじめる準備　$completed / 3', style: headline(22, color: c.ink))),
                const SizedBox(height: 8),
                Text('Androidの「ユーザー補助（アクセシビリティ）」などを使います。', style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 12),
                const JourneyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Caption('使うこと'), SizedBox(height: 4), _Bullet('どのアプリが前面に来たか')],
                  ),
                ),
                const SizedBox(height: 8),
                const JourneyCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Caption('読まないもの'),
                      SizedBox(height: 4),
                      _Bullet('画面内の文章・メッセージ'),
                      _Bullet('パスワード・入力内容'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _Permission(
                  title: 'アクセシビリティ',
                  reason: '対象アプリの起動を検知します。',
                  enabled: permissions.accessibilityEnabled,
                  onTap: widget.bridge.openAccessibilitySettings,
                ),
                _Permission(
                  title: '他のアプリの上に表示',
                  reason: '開く前の1問と、目的・時間の確認を表示します。',
                  enabled: permissions.overlayEnabled,
                  onTap: widget.bridge.openOverlaySettings,
                ),
                _Permission(
                  title: '通知',
                  reason: '利用中の残り時間を通知で表示します。',
                  enabled: permissions.timerNotificationsEnabled,
                  onTap: permissions.timerNotificationsEnabled
                      ? widget.bridge.openNotificationSettings
                      : widget.bridge.requestNotificationPermission,
                ),
                const SizedBox(height: 8),
                const Caption('検知した情報、入力した目的、利用履歴、問題は端末内だけで使い、外部に送信しません。Androidの設定からいつでも解除できます。'),
                const SizedBox(height: 20),
                FilledButton(
                  key: const ValueKey('accept_intro_button'),
                  onPressed: hasExam ? _next : null,
                  child: Text(button),
                ),
                const SizedBox(height: 8),
                Caption(
                  hasExam ? '設定から戻ると、許可の状態を確認します。' : 'めざす検定を入力すると先へ進めます。',
                  align: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(top: 9, right: 8),
          decoration: BoxDecoration(shape: BoxShape.circle, color: JourneyColors.of(context).muted),
        ),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
      ],
    ),
  );
}

class _Permission extends StatelessWidget {
  const _Permission({
    required this.title,
    required this.reason,
    required this.enabled,
    required this.onTap,
  });
  final String title, reason;
  final bool enabled;
  final Future<void> Function() onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        enabled ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: enabled ? c.moss : c.line,
      ),
      title: Text(title),
      subtitle: Text(reason, style: Theme.of(context).textTheme.bodySmall),
      trailing: enabled
          ? const Caption('✓ 許可済み')
          : TextButton(
              onPressed: () async {
                try {
                  await onTap();
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('設定を開けませんでした。もう一度お試しください。')),
                    );
                  }
                }
              },
              child: const Text('設定'),
            ),
    );
  }
}
