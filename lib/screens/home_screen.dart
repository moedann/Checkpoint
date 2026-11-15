import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'journey_goal_editor.dart';
import 'quiz_screen.dart';

/// ホーム（UI設計 v0.2 §5.2、B-1／B-2）。
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.bridge,
    required this.snapshot,
    required this.onRefresh,
    required this.onOpenSettings,
    required this.onOpenBooks,
    this.now,
  });
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenBooks;

  /// テスト用の現在時刻。
  final DateTime Function()? now;
  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  bool busy = false;
  late ReviewQuestion? next = pickNextQuestion(widget.snapshot);

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot) {
      final current = next;
      final stillValid = current != null &&
          widget.snapshot.journeyQuestions.any((q) => q.id == current.id && q.isEnabled) &&
          widget.snapshot.selectedQuestionBookIds.contains(current.bookId);
      if (!stillValid) next = pickNextQuestion(widget.snapshot);
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      await widget.onRefresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('操作を完了できませんでした')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> depart() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => QuizScreen(bridge: widget.bridge, initial: widget.snapshot, first: next)),
    );
    await widget.onRefresh();
    if (mounted) setState(() => next = pickNextQuestion(widget.snapshot, previousId: next?.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final c = JourneyColors.of(context);
    final now = (widget.now ?? DateTime.now)();
    final progress = JourneyProgress.from(s);
    final status = HomeStatus.of(s);
    final today = studyOn(s.studyLog, now);
    final days = daysUntilExam(s.journey, now);
    final nextBook = next == null ? null : progress.bookOf(next!.bookId);
    final text = Theme.of(context).textTheme;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('チェックポイント', style: headline(17, color: c.ink))),
              if (status.healthy) Text('✓ 動作中', style: text.bodySmall),
            ],
          ),
          const SizedBox(height: 16),
          if (status.healthy) ...[
            Semantics(header: true, child: Text('一歩ずつ、\n前へ。', style: headline(38, color: c.ink, height: 1.2))),
            const SizedBox(height: 12),
            Caption(japaneseDate(now)),
            Text.rich(
              TextSpan(
                style: text.bodyMedium,
                children: [
                  TextSpan(text: '${today.attempted}', style: headline(22, color: c.verm)),
                  const TextSpan(text: ' 問の足あと'),
                ],
              ),
            ),
          ] else
            _StatusCard(
              status: status,
              busy: busy,
              onSettings: widget.onOpenSettings,
              onResume: () => run(widget.bridge.resumeFeature),
            ),
          if (s.journey.hasExam) ...[
            const SizedBox(height: 6),
            Caption(days == null ? s.journey.examName : '${s.journey.examName}・試験まであと$days日'),
          ],
        ],
      ),
    );
    final cards = _cards(context, s, status, nextBook);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              // モック B-1 と同じく、切符は山の絵の下の方（手前の淡い層）に重ねる。
              Stack(
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Padding(
                        padding: EdgeInsets.only(top: status.healthy ? 112 : 170, bottom: 120),
                        child: Opacity(
                          opacity: status.healthy ? 1 : .35,
                          child: JourneyHero(
                            progress: progress.fraction,
                            stageCount: progress.stageCount,
                            showRoad: progress.hasQuestions,
                          ),
                        ),
                      ),
                    ),
                  ),
                  header,
                  Positioned(left: 0, right: 0, bottom: 0, child: cards),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cards(BuildContext context, AppSnapshot s, HomeStatus status, BookProgress? nextBook) => Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (s.activeSession != null) ...[
                      _ActiveSession(session: s.activeSession!),
                      const SizedBox(height: 8),
                    ],
                    if (!s.journey.hasExam) ...[
                      _LinkRow(
                        caption: 'めざす検定',
                        title: 'まだ決めていません',
                        action: '決める',
                        onTap: () async {
                          final changed = await showJourneyGoalEditor(context, widget.bridge, s.journey);
                          if (changed) await widget.onRefresh();
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                    _TodayTicket(
                      book: nextBook,
                      hasQuestions: next != null,
                      primary: status.healthy,
                      onDepart: depart,
                      onOpenBooks: widget.onOpenBooks,
                    ),
                  ],
                ),
              );
}

/// ホームの状態の優先順（v0.1 §5.1：オフ→一時停止→許可→サービス停止）。
class HomeStatus {
  const HomeStatus._(this.healthy, this.title, this.detail, {this.paused = false});
  final bool healthy, paused;
  final String title, detail;

  factory HomeStatus.of(AppSnapshot s) {
    final p = s.permissionSummary;
    if (!s.checkpointEnabled) {
      return const HomeStatus._(false, 'Checkpointはオフです', '設定から再びオンにできます。アプリ内の1問は続けられます。');
    }
    if (s.pauseSummary.isPaused) {
      return HomeStatus._(false, '一時停止中', s.pauseSummary.description, paused: true);
    }
    if (!p.accessibilityEnabled) {
      return const HomeStatus._(false, '設定が必要です', '「アクセシビリティ」が有効になっていません。アプリを開く前の確認を出せません。');
    }
    if (!p.overlayEnabled) {
      return const HomeStatus._(false, '設定が必要です', '「他のアプリの上に表示」が許可されていません。アプリを開く前の1問を出せません。');
    }
    if (!p.serviceRunning) {
      return const HomeStatus._(false, '動作の確認が必要です', '設定でアクセシビリティの状態を確認してください。');
    }
    return const HomeStatus._(true, '動作中', '');
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status, required this.busy, required this.onSettings, required this.onResume});
  final HomeStatus status;
  final bool busy;
  final VoidCallback onSettings, onResume;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: c.sand,
        borderRadius: BorderRadius.circular(journeyRadius),
        border: Border.all(color: c.verm, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('！ ${status.title}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c.verm)),
          ),
          const SizedBox(height: 4),
          Text(status.detail, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: busy ? null : (status.paused ? onResume : onSettings),
            child: Text(status.paused ? '再開する' : '設定する'),
          ),
        ],
      ),
    );
  }
}

class _TodayTicket extends StatelessWidget {
  const _TodayTicket({
    required this.book,
    required this.hasQuestions,
    required this.primary,
    required this.onDepart,
    required this.onOpenBooks,
  });
  final BookProgress? book;
  final bool hasQuestions, primary;
  final VoidCallback onDepart, onOpenBooks;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final button = primary
        ? FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: hasQuestions ? onDepart : onOpenBooks,
            child: Text(hasQuestions ? '出発する　→' : '問題集を取り込む'),
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: hasQuestions ? onDepart : onOpenBooks,
            child: Text(hasQuestions ? '出発する　→' : '問題集を取り込む'),
          );
    return JourneyTicket(
      stub: const PeakMark(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Caption('今日の1問'),
          Text(
            hasQuestions ? (book?.book.title ?? '問題集') : '問題集がまだありません',
            style: headline(22, color: c.ink, height: 1.35),
          ),
          if (hasQuestions && book != null) Caption('第${book!.stage}ステージ'),
          if (!hasQuestions) const Caption('ファイル・貼り付け・AIで作る'),
          const SizedBox(height: 8),
          button,
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.caption, required this.title, required this.action, required this.onTap});
  final String caption, title, action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => JourneyCard(
    padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Caption(caption), Text(title, style: Theme.of(context).textTheme.titleMedium)],
          ),
        ),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );
}

class _ActiveSession extends StatelessWidget {
  const _ActiveSession({required this.session});
  final ActiveSessionSummary session;
  @override
  Widget build(BuildContext context) {
    final total = (session.remainingMillis / 1000).ceil().clamp(0, 99999);
    final clock = '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';
    final text = Theme.of(context).textTheme;
    return JourneyCard(
      sand: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Caption('${session.applicationLabel}・いまの目的'),
          Text(session.purposeText.isEmpty ? '目的未設定' : session.purposeText, style: text.titleMedium),
          Text('残り $clock', style: text.bodyMedium),
          // チェックポイント（戻る場所）は利用中だけ、開く時に置いたものを事実として示す。
          // 検定と同じとは限らないので、検定名で補わない。ここでは変えない。
          if (session.returnPoint.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            const Caption('いまのチェックポイント（戻る場所）'),
            Text(session.returnPoint, style: text.titleMedium),
          ],
        ],
      ),
    );
  }
}
