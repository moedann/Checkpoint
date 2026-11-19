import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_ui.dart';
import 'analytics_screen.dart';
import 'quiz_screen.dart';
import 'settings_screen.dart' show formatUsage;

/// 旅の記録（UI設計 v0.3 §5、D-053）。
///
/// 1枚＝1つの問い。横にめくる。各カードは「問い → 答え（一文）→ 図 → 次の一歩」の順で、
/// カードが真ん中に来た時に図が動く（線が引かれ、棒が伸び、数字が数え上がる）。
class JourneyRecordScreen extends StatefulWidget {
  const JourneyRecordScreen({super.key, required this.bridge, required this.snapshot, required this.onRefresh, this.now});
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  final Future<void> Function() onRefresh;
  final DateTime Function()? now;
  @override
  State<JourneyRecordScreen> createState() => _JourneyRecordScreenState();
}

typedef _Week = ({int made, int extended, List<AppUsage> apps});

class _JourneyRecordScreenState extends State<JourneyRecordScreen> with SingleTickerProviderStateMixin {
  final _pages = PageController(viewportFraction: .9);
  late final AnimationController _play = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  int _page = 0;
  bool _month = false;
  late Future<_Week> _week = _loadWeek();
  bool _started = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _restart();
  }

  void _restart() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _play.value = 1;
    } else {
      _play.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant JourneyRecordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.snapshot != widget.snapshot) _week = _loadWeek();
  }

  @override
  void dispose() {
    _pages.dispose();
    _play.dispose();
    super.dispose();
  }

  /// 今週、目的を決めて開いた回数と延長した回数（週が月をまたぐ時は2か月分を読む）、今月のアプリごとの時間。
  Future<_Week> _loadWeek() async {
    final days = studyThisWeek(const [], _now).days;
    final months = {for (final d in days) (d.day.year, d.day.month)};
    var made = 0, extended = 0;
    var apps = <AppUsage>[];
    for (final (y, m) in months) {
      final data = await widget.bridge.loadMonthlyDashboard(y, m);
      if (y == _now.year && m == _now.month) apps = data.topByUsage;
      for (final d in data.daily) {
        if (days.any((w) => w.day.year == y && w.day.month == m && w.day.day == d.day)) {
          made += d.purposeCount;
          extended += d.extensionCount;
        }
      }
    }
    return (made: made, extended: extended, apps: apps);
  }

  Future<void> _solve({bool onlyRetry = false}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => QuizScreen(bridge: widget.bridge, initial: widget.snapshot, onlyRetry: onlyRetry)),
    );
    await widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final cards = [
      _PaceCard(forecast: PaceForecast.of(s, _now), play: _play, onSolve: _solve),
      _WeekCard(snapshot: s, now: _now, play: _play, month: _month, onMonth: (v) => setState(() => _month = v)),
      FutureBuilder<_Week>(
        future: _week,
        builder: (context, w) => _SnsCard(snapshot: s, now: _now, week: w.data, failed: w.hasError, play: _play, bridge: widget.bridge),
      ),
      _WeakCard(snapshot: s, play: _play, onSolve: () => _solve(onlyRetry: true)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('旅の記録')),
      body: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: math.max(box.maxHeight, 560),
              child: Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      key: const ValueKey('record_pages'),
                      controller: _pages,
                      itemCount: cards.length,
                      onPageChanged: (i) {
                        setState(() => _page = i);
                        _restart();
                      },
                      itemBuilder: (context, i) => AnimatedScale(
                        scale: i == _page ? 1 : .94,
                        duration: const Duration(milliseconds: 300),
                        child: AnimatedOpacity(
                          opacity: i == _page ? 1 : .55,
                          duration: const Duration(milliseconds: 300),
                          child: Padding(padding: const EdgeInsets.fromLTRB(5, 4, 5, 4), child: cards[i]),
                        ),
                      ),
                    ),
                  ),
                  _Dots(count: cards.length, index: _page),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});
  final int count, index;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Semantics(
      label: '$count枚中${index + 1}枚目',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 3.5),
                width: i == index ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(color: i == index ? c.verm : c.hair, borderRadius: BorderRadius.circular(4)),
              ),
          ],
        ),
      ),
    );
  }
}

/// カードの枠：問い → 答え → 図 → 次の一歩 → 期間。
class _Card extends StatelessWidget {
  const _Card({required this.question, required this.answer, required this.body, this.action, required this.period});
  final String question;
  final InlineSpan answer;
  final Widget body;
  final Widget? action;
  final String period;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.hair)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(question, style: TextStyle(color: c.muted, fontWeight: FontWeight.w700, fontSize: 13))),
          const SizedBox(height: 4),
          Text.rich(answer, style: headline(19, color: c.ink, height: 1.45)),
          const SizedBox(height: 10),
          Expanded(child: body),
          if (action != null) ...[const SizedBox(height: 8), action!],
          const SizedBox(height: 6),
          Caption(period),
        ],
      ),
    );
  }
}

TextSpan _em(BuildContext context, String text) => TextSpan(text: text, style: TextStyle(color: JourneyColors.of(context).verm));

/// 数え上がる数字。
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.play, this.style});
  final int value;
  final Animation<double> play;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: play,
    builder: (_, _) => Text('${(value * Curves.easeOutCubic.transform(play.value)).round()}', style: style),
  );
}

// ---------- 1. 試験に間に合う？ ----------

class _PaceCard extends StatelessWidget {
  const _PaceCard({required this.forecast, required this.play, required this.onSolve});
  final PaceForecast forecast;
  final Animation<double> play;
  final VoidCallback onSolve;

  @override
  Widget build(BuildContext context) {
    final f = forecast;
    final InlineSpan answer;
    if (f.total == 0) {
      answer = const TextSpan(text: '本棚で使う本を選ぶと、見通しが出ます。');
    } else if (f.done) {
      answer = TextSpan(children: [const TextSpan(text: '使っている本の'), _em(context, '全${f.total}問'), const TextSpan(text: 'を理解できています。')]);
    } else if (f.reachOn == null) {
      answer = TextSpan(children: [
        const TextSpan(text: 'まだ見通しが出せません。'),
        if (f.perDay != null) ...[const TextSpan(text: '1日 '), _em(context, '${f.perDay}問'), const TextSpan(text: 'で試験日に全問へ届きます。')] else const TextSpan(text: '解いた日が増えると出ます。'),
      ]);
    } else if (f.inTime) {
      final spare = f.exam?.difference(f.reachOn!).inDays;
      answer = TextSpan(children: [
        const TextSpan(text: 'このままなら'),
        _em(context, '${f.reachOn!.month}月${f.reachOn!.day}日'),
        const TextSpan(text: 'ごろ全問に届きます。'),
        if (spare != null && spare > 0) ...[const TextSpan(text: '試験まで'), _em(context, '$spare日'), const TextSpan(text: 'の余裕。')],
      ]);
    } else {
      answer = TextSpan(children: [
        const TextSpan(text: 'このままだと試験日に'),
        _em(context, '${f.atExam ?? f.understood}／${f.total}問'),
        const TextSpan(text: '。'),
        if (f.perDay != null) ...[const TextSpan(text: '1日 '), _em(context, '${f.perDay}問'), const TextSpan(text: 'で全部に届きます。')],
      ]);
    }
    return _Card(
      question: '試験に間に合う？',
      answer: answer,
      body: f.total == 0 ? const SizedBox.shrink() : _PaceChart(forecast: f, play: play),
      action: f.total == 0 || f.done ? null : FilledButton(key: const ValueKey('record_depart'), onPressed: onSolve, child: const Text('出発する →')),
      period: '理解できた問題（使っている本、全期間）と、今のペースの見通し',
    );
  }
}

class _PaceChart extends StatelessWidget {
  const _PaceChart({required this.forecast, required this.play});
  final PaceForecast forecast;
  final Animation<double> play;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '理解できた問題 ${forecast.understood}問（全${forecast.total}問）',
    child: AnimatedBuilder(
      animation: play,
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: _PacePainter(forecast, JourneyColors.of(context), Curves.easeOutCubic.transform(play.value), Theme.of(context).textTheme.bodySmall!),
      ),
    ),
  );
}

class _PacePainter extends CustomPainter {
  _PacePainter(this.f, this.c, this.t, this.label);
  final PaceForecast f;
  final JourneyColors c;
  final double t;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, bottom = 22.0, top = 10.0, right = 8.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;
    final today = f.start.add(Duration(days: f.history.length - 1));
    var end = today.add(const Duration(days: 7));
    if (f.exam != null && f.exam!.isAfter(end)) end = f.exam!;
    if (f.reachOn != null && f.reachOn!.isAfter(end)) end = f.reachOn!;
    final span = math.max(1, end.difference(f.start).inDays);
    double x(DateTime d) => left + w * d.difference(f.start).inDays / span;
    double y(num v) => top + h * (1 - v / math.max(1, f.total));
    void text(String s, Offset at, {Color? color, bool alignRight = false, bool center = false}) {
      final tp = TextPainter(text: TextSpan(text: s, style: label.copyWith(fontSize: 10, color: color ?? c.muted)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, at - Offset(alignRight ? tp.width : center ? tp.width / 2 : 0, 0));
    }

    final grid = Paint()..color = c.hair..strokeWidth = 1;
    canvas.drawLine(Offset(left, y(0)), Offset(left + w, y(0)), grid);
    for (var d = 0.0; d < w; d += 6) {
      canvas.drawLine(Offset(left + d, y(f.total)), Offset(left + d + 2, y(f.total)), grid);
    }
    text('${f.total}', Offset(left - 4, y(f.total) - 6), alignRight: true);
    text('0', Offset(left - 4, y(0) - 6), alignRight: true);

    // 試験日
    if (f.exam != null) {
      final ex = x(f.exam!);
      canvas.drawLine(Offset(ex, top), Offset(ex, y(0)), Paint()..color = c.moss..strokeWidth = 1.5);
      text('試験 ${f.exam!.month}/${f.exam!.day}', Offset(ex, y(0) + 6), color: c.moss, alignRight: true);
    }

    // これまで：線を左から引く
    final pts = [for (var i = 0; i < f.history.length; i++) Offset(x(f.start.add(Duration(days: i))), y(f.history[i]))];
    if (pts.length == 1) pts.add(pts.first);
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    final metric = line.computeMetrics().firstOrNull;
    final verm = Paint()
      ..color = c.verm
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (metric != null) canvas.drawPath(metric.extractPath(0, metric.length * math.min(1, t / .7)), verm);

    // 見通し：後から薄く出す
    final now = pts.last;
    final fade = ((t - .65) / .35).clamp(0.0, 1.0);
    if (fade > 0 && f.reachOn != null && !f.done) {
      final target = Offset(x(f.reachOn!), y(f.total));
      final dash = Paint()
        ..color = c.verm.withValues(alpha: .7 * fade)
        ..strokeWidth = 2;
      final v = target - now, len = v.distance;
      for (var d = 0.0; d < len; d += 8) {
        canvas.drawLine(now + v * (d / len), now + v * (math.min(d + 4, len) / len), dash);
      }
      text('${f.reachOn!.month}/${f.reachOn!.day}', Offset(target.dx, y(0) + 6), color: c.verm.withValues(alpha: fade), center: true);
    }
    if (t > .6) {
      canvas.drawCircle(now, 4.5, Paint()..color = c.verm);
      text('${f.understood}問', now + const Offset(7, -16), color: c.ink);
    }
    text('今日', Offset(now.dx, y(0) + 6), center: true);
  }

  @override
  bool shouldRepaint(_PacePainter old) => old.t != t || old.f != f || old.c != c;
}

// ---------- 2. 今週はどれだけ解いた？ ----------

class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.snapshot, required this.now, required this.play, required this.month, required this.onMonth});
  final AppSnapshot snapshot;
  final DateTime now;
  final Animation<double> play;
  final bool month;
  final ValueChanged<bool> onMonth;

  @override
  Widget build(BuildContext context) {
    final log = snapshot.studyLog;
    final week = studyThisWeek(log, now);
    final last = studyThisWeek(log, now.subtract(const Duration(days: 7)));
    final days = month
        ? [for (var d = 1; d <= DateTime(now.year, now.month + 1, 0).day; d++) studyOn(log, DateTime(now.year, now.month, d))]
        : week.days;
    final monthTotal = days.fold(0, (v, d) => v + d.attempted);
    return _Card(
      question: month ? '今月はどれだけ解いた？' : '今週はどれだけ解いた？',
      answer: month
          ? TextSpan(children: [const TextSpan(text: '今月'), _em(context, '$monthTotal問'), const TextSpan(text: '。')])
          : TextSpan(children: [const TextSpan(text: '今週'), _em(context, '${week.attempted}問'), TextSpan(text: '。先週は${last.attempted}問。')]),
      body: Semantics(
        label: [for (final d in days) '${month ? '${d.day.day}日' : weekdayLabel(d.day)} 取り組んだ${d.attempted} 理解できた${d.understood}'].join('、'),
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: play,
            builder: (context, _) => _Bars(days: days, ghost: month ? null : last.days, t: play.value, labels: !month),
          ),
        ),
      ),
      action: SegmentedButton<bool>(
        key: const ValueKey('record_period'),
        segments: const [ButtonSegment(value: false, label: Text('週')), ButtonSegment(value: true, label: Text('月'))],
        selected: {month},
        showSelectedIcon: false,
        onSelectionChanged: (v) => onMonth(v.first),
      ),
      period: month ? '灰＝取り組んだ、朱＝理解できた（今月）' : '濃い棒＝今週（朱は理解できた）、薄い棒＝先週',
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.days, required this.ghost, required this.t, required this.labels});
  final List<DayStudy> days;
  final List<DayStudy>? ghost;
  final double t;
  final bool labels;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final peak = [...days.map((d) => d.attempted), ...?ghost?.map((d) => d.attempted), 1].reduce(math.max);
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // 棒の上の数字の分をあける（文字の大きさに合わせる。2026-11-17 の実機確認で高さ固定がはみ出した）
              final h = math.max(0.0, box.maxHeight - MediaQuery.textScalerOf(context).scale(10) * 1.6 - 2);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < days.length; i++)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: days.length > 7 ? .8 : 4),
                        child: Builder(builder: (_) {
                          // 曜日の順に少しずつ遅れて伸びる
                          final k = Curves.easeOutCubic.transform(((t * 1.4) - i * (.4 / days.length)).clamp(0.0, 1.0));
                          final d = days[i];
                          final bar = (d.attempted / peak * h * k).clamp(d.attempted == 0 ? 2.0 : 3.0, h).toDouble();
                          final und = d.attempted == 0 ? 0.0 : bar * d.understood / d.attempted;
                          final g = ghost == null ? 0.0 : (ghost![i].attempted / peak * h * k).clamp(1.0, h).toDouble();
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (ghost != null) ...[
                                Expanded(flex: 2, child: Container(height: g, decoration: BoxDecoration(color: c.hair, borderRadius: BorderRadius.circular(2)))),
                                const SizedBox(width: 2),
                              ],
                              Expanded(
                                flex: 5,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (labels && d.attempted > 0 && k > .9) Text('${d.attempted}', style: const TextStyle(fontSize: 10)),
                                    ClipRRect(
                                      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                      child: SizedBox(
                                        height: bar,
                                        child: Stack(
                                          alignment: Alignment.bottomCenter,
                                          children: [
                                            Positioned.fill(child: ColoredBox(color: c.line)),
                                            SizedBox(height: und, width: double.infinity, child: ColoredBox(color: c.verm)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        if (labels)
          Row(children: [for (final d in days) Expanded(child: Caption(weekdayLabel(d.day), align: TextAlign.center))])
        else
          Row(children: [const Caption('1日'), const Spacer(), Caption('${days.length}日')]),
      ],
    );
  }
}

// ---------- 3. SNSに流されなかった？ ----------

class _SnsCard extends StatelessWidget {
  const _SnsCard({required this.snapshot, required this.now, required this.week, required this.failed, required this.play, required this.bridge});
  final AppSnapshot snapshot;
  final DateTime now;
  final _Week? week;
  final bool failed;
  final Animation<double> play;
  final NanishiniBridge bridge;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final w = week;
    final returned = returnedThisWeek(snapshot.returnedAt, now);
    final studied = countThisWeek(snapshot.studyChosenAt, now);
    final answer = w == null
        ? TextSpan(text: failed ? '記録を読めませんでした。' : '読み込んでいます…')
        : TextSpan(children: [
            const TextSpan(text: '目的を決めて開いた'),
            _em(context, '${w.made}回'),
            const TextSpan(text: '。時間切れで戻ると選んだのは'),
            _em(context, '$returned回'),
            const TextSpan(text: '。'),
          ]);
    final maxApp = (w?.apps.isEmpty ?? true) ? 1 : w!.apps.first.usageSeconds.clamp(1, 1 << 31);
    Widget num(String label, int? v, Key key) => Container(
      key: key,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(color: c.paper, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Caption(label), v == null ? Text('—', style: headline(22, color: c.ink)) : _Count(value: v, play: play, style: headline(22, color: c.ink))],
      ),
    );
    return _Card(
      question: 'SNSに流されなかった？',
      answer: answer,
      body: ListView(
        padding: EdgeInsets.zero,
        physics: const ClampingScrollPhysics(),
        children: [
          // 高さは文字に合わせる（文字が大きいと見出しが2行になるため、比率で固定しない）
          for (final pair in [
            [num('目的を決めて開いた', w?.made, const ValueKey('sns_made')), num('戻ると選んだ', returned, const ValueKey('sns_returned'))],
            [num('延長した', w?.extended, const ValueKey('sns_extended')), num('1問から勉強に戻った', studied, const ValueKey('sns_studied'))],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [Expanded(child: pair[0]), const SizedBox(width: 8), Expanded(child: pair[1])],
                ),
              ),
            ),
          const SizedBox(height: 10),
          for (final a in (w?.apps ?? const <AppUsage>[]).take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 78, child: Text(a.applicationLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                  Expanded(
                    child: AnimatedBuilder(
                      animation: play,
                      builder: (context, _) => Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: (a.usageSeconds / maxApp * Curves.easeOutCubic.transform(play.value)).clamp(0.02, 1.0),
                          child: Container(height: 8, decoration: BoxDecoration(color: c.line, borderRadius: BorderRadius.circular(4))),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(formatUsage(a.usageSeconds), style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ),
        ],
      ),
      action: OutlinedButton(
        key: const ValueKey('record_apps'),
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AnalyticsScreen(bridge: bridge))),
        child: const Text('アプリごとの利用 →'),
      ),
      period: '今週（アプリの時間は今月）。戻ると選んだ＝時間切れで［達成した］か［脱線した］を選んだ回数',
    );
  }
}

// ---------- 4. どこが苦手？ ----------

class _WeakCard extends StatelessWidget {
  const _WeakCard({required this.snapshot, required this.play, required this.onSolve});
  final AppSnapshot snapshot;
  final Animation<double> play;
  final VoidCallback onSolve;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final s = snapshot;
    final retry = s.journeyQuestions.where((q) => q.isEnabled && q.lastCorrect == false).toList();
    final byBook = <String, int>{};
    for (final q in retry) {
      byBook[q.bookId] = (byBook[q.bookId] ?? 0) + 1;
    }
    final titles = {for (final b in s.journeyBooks) b.id: b.title};
    final rows = byBook.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return _Card(
      question: 'どこが苦手？',
      answer: retry.isEmpty
          ? const TextSpan(text: 'もう一度解きたい問題はありません。')
          : TextSpan(children: [const TextSpan(text: 'もう一度解きたい問題が'), _em(context, '${retry.length}問'), const TextSpan(text: 'あります。')]),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          for (final r in rows)
            Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.hair))),
              child: Row(
                children: [
                  Expanded(child: Text(titles[r.key] ?? '本', maxLines: 2, overflow: TextOverflow.ellipsis)),
                  _Count(value: r.value, play: play, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Text('問', style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ),
      action: retry.isEmpty ? null : FilledButton(key: const ValueKey('record_retry'), onPressed: onSolve, child: Text('${retry.length}問をまとめて解く')),
      period: 'いま（直近の答えが不正解の問題）',
    );
  }
}
