import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'journey_goal_editor.dart';
import 'quiz_screen.dart';
import 'settings_screen.dart' show showPauseSheet;
import 'trail_demo_screen.dart';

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
      _loadCheckpoints();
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

  /// 道に描く期間の、日ごとのチェックポイントの回数（D-052）。読み込み中は前の値を使う。
  Map<DateTime, int> checkpoints = const {};

  @override
  void initState() {
    super.initState();
    _loadCheckpoints();
  }

  Future<void> _loadCheckpoints() async {
    final now = (widget.now ?? DateTime.now)();
    final from = Trail.of(widget.snapshot.journey, const [], const {}, now).start;
    try {
      final v = await loadTrailCheckpoints(widget.bridge, from, now);
      if (mounted) setState(() => checkpoints = v);
    } catch (_) {
      // 読めない時は旗を出さないだけ
    }
  }

  Future<void> editGoal() async {
    if (await showJourneyGoalEditor(context, widget.bridge, widget.snapshot.journey)) await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final c = JourneyColors.of(context);
    final now = (widget.now ?? DateTime.now)();
    final progress = JourneyProgress.from(s);
    final status = HomeStatus.of(s);
    final days = daysUntilExam(s.journey, now);
    final nextBook = next == null ? null : progress.bookOf(next!.bookId);
    final trail = Trail.of(s.journey, s.studyLog, checkpoints, now);
    final text = Theme.of(context).textTheme;
    final exam = s.journey.examDay;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('チェックポイント', style: headline(17, color: c.ink))),
              if (status.healthy)
                TextButton(
                  key: const ValueKey('home_status'),
                  onPressed: () => showPauseSheet(context, widget.bridge, onDone: widget.onRefresh),
                  child: Text('✓ 動作中', style: text.bodySmall),
                ),
            ],
          ),
          const SizedBox(height: 4),
          if (status.healthy) ...[
            InkWell(
              key: const ValueKey('home_goal'),
              onTap: editGoal,
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(s.journey.hasExam ? s.journey.examName : '一歩ずつ、前へ。', style: headline(26, color: c.ink, height: 1.25)),
                  ),
                  if (days != null && exam != null)
                    Text.rich(
                      TextSpan(
                        style: text.bodySmall,
                        children: [
                          const TextSpan(text: '試験まで あと '),
                          TextSpan(text: '$days', style: headline(26, color: c.verm, height: 1.2)),
                          TextSpan(text: ' 日・${japaneseDate(exam)}'),
                        ],
                      ),
                    )
                  else if (s.journey.hasExam)
                    Caption(exam == null ? '試験日を入れる →' : '試験日を過ぎました。次の試験日を入れる →'),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Semantics(
              label: '${japaneseDate(now)}、今日 足あと${trail.today.attempted}、旗${trail.today.checkpoints}',
              child: ExcludeSemantics(
                child: Row(
                  children: [
                    Caption(japaneseDate(now)),
                    const SizedBox(width: 12),
                    const _MarkIcon(flag: false),
                    Text(' 足あと ', style: text.bodySmall),
                    Text('${trail.today.attempted}', style: headline(17, color: c.ink)),
                    const SizedBox(width: 12),
                    const _MarkIcon(flag: true),
                    Text(' 旗 ', style: text.bodySmall),
                    Text('${trail.today.checkpoints}', style: headline(17, color: c.ink)),
                  ],
                ),
              ),
            ),
          ] else
            _StatusCard(
              status: status,
              busy: busy,
              onSettings: widget.onOpenSettings,
              onResume: () => run(widget.bridge.resumeFeature),
            ),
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
                          // デバッグ版だけ：長押しで架空データの山を開く
                          child: GestureDetector(
                            onLongPress: kDebugMode ? () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const TrailDemoScreen())) : null,
                            child: JourneyTrailView(trail: trail),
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

/// 見出しの行の小さな印。絵の足あと・旗と同じ形（凡例の文は置かない、v0.3 §3）。
class _MarkIcon extends StatelessWidget {
  const _MarkIcon({required this.flag});
  final bool flag;
  @override
  Widget build(BuildContext context) => SizedBox(width: 14, height: 14, child: CustomPaint(painter: _MarkPainter(JourneyColors.of(context), flag)));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.c, this.flag);
  final JourneyColors c;
  final bool flag;
  @override
  void paint(Canvas canvas, Size size) {
    if (flag) {
      canvas.drawLine(const Offset(3, 13), const Offset(3, 1), Paint()..color = c.ink..strokeWidth = 1.4);
      canvas.drawPath(Path()..moveTo(3.6, 1.5)..lineTo(11.6, 1.5)..lineTo(9.4, 4.1)..lineTo(11.6, 6.7)..lineTo(3.6, 6.7)..close(), Paint()..color = c.moss);
    } else {
      final p = Paint()..color = c.verm;
      canvas.drawOval(Rect.fromCenter(center: const Offset(4.5, 9), width: 4.8, height: 6.4), p);
      canvas.drawOval(Rect.fromCenter(center: const Offset(10, 5), width: 4.8, height: 6.4), p);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.c != c || old.flag != flag;
}
