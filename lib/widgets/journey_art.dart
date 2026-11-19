import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../journey.dart';
import '../theme/app_theme.dart';

/// 山と道の絵（design/ui/v0.2/assets/journey-hero-*.svg を移植）。
///
/// 山の層は固定の絵。道・区切りの点・いまの位置は進み具合 [progress]（0〜1）と
/// 区切りの数 [stageCount] からコードで描く（§3.4）。
class JourneyHero extends StatelessWidget {
  const JourneyHero({
    super.key,
    required this.progress,
    required this.stageCount,
    this.showRoad = true,
  });

  final double progress;
  final int stageCount;

  /// 問題集が無い間は道を点線だけにし、いまの位置を出さない（§6.2）。
  final bool showRoad;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 360 / 380,
      child: CustomPaint(
        painter: JourneyHeroPainter(
          colors: JourneyColors.of(context),
          progress: progress.clamp(0, 1).toDouble(),
          stageCount: stageCount < 1 ? 1 : stageCount,
          showRoad: showRoad,
        ),
      ),
    ),
  );
}

Path _poly(List<double> xy, {bool close = true}) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  if (close) p.close();
  return p;
}

/// 道全体（左下の起点→頂上の旗）。SVG の朱の道と点線の道をつないだもの。
Path roadPath() => Path()
  ..moveTo(30, 376)
  ..cubicTo(50, 365, 55, 355, 62, 348)
  ..cubicTo(75, 335, 95, 322, 110, 312)
  ..cubicTo(135, 298, 160, 298, 178, 288)
  ..cubicTo(196, 278, 170, 270, 182, 262)
  ..cubicTo(200, 248, 225, 232, 240, 215)
  ..cubicTo(255, 198, 236, 185, 246, 168)
  ..cubicTo(254, 152, 252, 142, 258, 130)
  ..cubicTo(262, 118, 266, 106, 268, 96);

/// 山の層（固定の絵）。座標は 360×380。ホームの道（D-052）と旧来の道で共用する。
void paintJourneyMountains(Canvas canvas, JourneyColors c) {
  Paint grad(Color a, Color b, {double y0 = 0, double y1 = 380}) => Paint()
    ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), [a, b]);

  // 空
  final sky = Path()
    ..moveTo(120, 0)
    ..lineTo(360, 0)
    ..lineTo(360, 190)
    ..cubicTo(332, 160, 302, 124, 268, 92)
    ..cubicTo(230, 60, 172, 28, 120, 0)
    ..close();
  canvas.drawPath(
    sky,
    Paint()..shader = ui.Gradient.linear(const Offset(120, 0), const Offset(220, 190), [c.teal2, c.teal]),
  );

  void layer(Path path, Paint fill, {double lift = 3, double blur = 3.5}) {
    canvas.drawPath(
      path.shift(Offset(0, -lift)),
      Paint()
        ..color = c.cast
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    canvas.drawPath(path, fill);
  }

  void flat(List<double> xy, Color color, [double opacity = 1]) =>
      canvas.drawPath(_poly(xy), Paint()..color = color.withValues(alpha: color.a * opacity));

  void trees(List<List<double>> circles) {
    for (final t in circles) {
      canvas.drawCircle(
        Offset(t[0], t[1] + 2),
        t[2],
        Paint()
          ..color = c.cast
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      );
    }
    for (final t in circles) {
      canvas.drawCircle(Offset(t[0], t[1]), t[2], Paint()..color = t[3] == 0 ? c.moss : c.moss2);
    }
  }

  // 奥の山
  layer(
    _poly([0, 252, 22, 240, 40, 228, 58, 200, 74, 208, 92, 196, 118, 226, 140, 204, 162, 186, 186, 160, 204, 150, 226, 124, 246, 112, 268, 92, 284, 110, 298, 122, 312, 142, 330, 150, 346, 166, 360, 172, 360, 380, 0, 380]),
    grad(c.m1, c.m1b, y0: 92),
  );
  flat([268, 92, 284, 110, 298, 122, 312, 142, 330, 150, 346, 166, 360, 172, 360, 262, 318, 252, 290, 214, 276, 168, 270, 128], c.shade);
  flat([186, 160, 204, 150, 212, 178, 196, 214, 172, 226], c.shade, .55);
  flat([268, 92, 246, 112, 226, 124, 204, 150, 224, 158, 248, 138, 262, 120], c.lite);
  flat([58, 200, 40, 228, 22, 240, 44, 244, 60, 224], c.lite, .7);

  // 2層目
  layer(
    _poly([0, 294, 20, 280, 52, 256, 70, 268, 88, 262, 112, 278, 134, 256, 172, 226, 196, 214, 232, 192, 252, 204, 272, 208, 292, 218, 318, 210, 340, 204, 360, 200, 360, 380, 0, 380]),
    grad(c.m2, c.m1, y0: 192),
  );
  flat([232, 192, 252, 204, 272, 208, 292, 218, 318, 210, 340, 204, 360, 200, 360, 262, 300, 256, 262, 232], c.shade, .7);
  flat([232, 192, 196, 214, 172, 226, 190, 236, 214, 218], c.lite, .8);
  trees([
    [306, 250, 10, 0],
    [320, 256, 9, 1],
    [332, 249, 7, 0],
    [313, 244, 6, 1],
  ]);

  // 3層目
  layer(
    _poly([0, 334, 30, 316, 72, 296, 100, 306, 152, 318, 180, 300, 222, 276, 250, 284, 302, 294, 330, 280, 360, 266, 360, 380, 0, 380]),
    grad(c.m3, c.m2, y0: 266),
  );
  flat([222, 276, 250, 284, 302, 294, 330, 280, 360, 266, 360, 330, 290, 328, 246, 306], c.shade, .6);
  flat([72, 296, 30, 316, 0, 334, 24, 338, 58, 318], c.lite, .8);
  trees([
    [34, 300, 10, 0],
    [48, 306, 9, 1],
    [23, 308, 7, 1],
    [40, 294, 6, 0],
  ]);

  // 手前
  layer(
    _poly([0, 366, 40, 352, 92, 336, 140, 346, 192, 354, 236, 340, 282, 326, 320, 334, 360, 342, 360, 380, 0, 380]),
    grad(c.m4, c.paper, y0: 326),
  );

}

class JourneyHeroPainter extends CustomPainter {
  JourneyHeroPainter({
    required this.colors,
    required this.progress,
    required this.stageCount,
    required this.showRoad,
  });

  final JourneyColors colors;
  final double progress;
  final int stageCount;
  final bool showRoad;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 360;
    canvas.save();
    canvas.scale(s);
    final c = colors;

    paintJourneyMountains(canvas, c);
    _paintRoad(canvas);
    canvas.restore();
  }

  void _paintRoad(Canvas canvas) {
    final c = colors;
    final metric = roadPath().computeMetrics().first;
    final len = metric.length;
    final reached = showRoad ? len * progress : 0.0;

    // これから：点線
    final dash = Paint()
      ..color = c.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var d = reached; d < len; d += 9) {
      canvas.drawPath(metric.extractPath(d, (d + 2).clamp(0, len).toDouble()), dash);
    }
    // ここまで：朱の道
    if (reached > 0) {
      final solid = metric.extractPath(0, reached);
      canvas.drawPath(
        solid.shift(const Offset(0, 2)),
        Paint()
          ..color = c.cast
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      );
      canvas.drawPath(
        solid,
        Paint()
          ..color = c.verm
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }

    // 区切りの点（20問ごと）
    final ring = Paint()
      ..color = c.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (var k = 1; k < stageCount; k++) {
      final at = len * k / stageCount;
      final pos = metric.getTangentForOffset(at)!.position;
      final passed = showRoad && at <= reached + .5;
      final r = passed ? 6.5 : 5.0;
      canvas.drawCircle(pos, r, Paint()..color = c.dot);
      canvas.drawCircle(pos, r, ring);
      if (passed) canvas.drawCircle(pos, 2.8, Paint()..color = c.verm);
    }

    // 頂上の旗
    canvas.drawLine(
      const Offset(268, 97),
      const Offset(268, 58),
      Paint()
        ..color = c.ink
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      Path()
        ..moveTo(269, 59)
        ..cubicTo(277, 56, 284, 65, 297, 62)
        ..lineTo(292, 75)
        ..cubicTo(282, 78, 277, 70, 269, 77)
        ..close(),
      Paint()..color = c.verm,
    );

    // いまの位置
    if (showRoad) {
      final pos = metric.getTangentForOffset(reached.clamp(0, len).toDouble())!.position;
      canvas.drawCircle(pos, 9.5 + 1.5, Paint()..color = c.dot);
      canvas.drawCircle(pos, 9.5 - 1.5, Paint()..color = c.verm);
    }
  }

  @override
  bool shouldRepaint(JourneyHeroPainter old) =>
      old.progress != progress ||
      old.stageCount != stageCount ||
      old.colors != colors ||
      old.showRoad != showRoad;
}

/// 小さい山と旗（peak-flag-*.svg）。切符の控え・節目に使う。
class PeakMark extends StatelessWidget {
  const PeakMark({super.key, this.width = 34});
  final double width;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: width,
      height: width * 90 / 120,
      child: CustomPaint(painter: _PeakPainter(JourneyColors.of(context))),
    ),
  );
}

class _PeakPainter extends CustomPainter {
  _PeakPainter(this.c);
  final JourneyColors c;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 120);
    void lifted(Path p, Color color) {
      canvas.drawPath(
        p.shift(const Offset(0, -2)),
        Paint()
          ..color = c.cast
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
      canvas.drawPath(p, Paint()..color = color);
    }

    lifted(_poly([0, 90, 22, 60, 44, 28, 54, 42, 62, 50, 84, 18, 98, 46, 120, 90]), c.m1);
    canvas.drawPath(_poly([84, 18, 98, 46, 120, 90, 92, 90, 86, 52]), Paint()..color = c.shade);
    canvas.drawPath(_poly([84, 18, 62, 50, 72, 54]), Paint()..color = c.lite);
    lifted(_poly([0, 90, 14, 74, 30, 60, 44, 70, 56, 76, 72, 62, 86, 52, 104, 72, 120, 90]), c.m3);
    canvas.drawLine(
      const Offset(84, 19),
      const Offset(84, 2),
      Paint()
        ..color = c.ink
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      Path()
        ..moveTo(85, 2)
        ..cubicTo(90, 0, 94, 6, 101, 4)
        ..lineTo(98, 12)
        ..cubicTo(93, 14, 90, 9, 85, 13)
        ..close(),
      Paint()..color = c.verm,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PeakPainter old) => old.c != c;
}

/// 下部タブのアイコン（icon-*.svg：方位磁針・本・山・道標）。
enum JourneyIcon { home, book, record, settings }

class JourneyTabIcon extends StatelessWidget {
  const JourneyTabIcon(this.icon, {super.key});
  final JourneyIcon icon;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 24,
    child: CustomPaint(painter: _TabIconPainter(icon, IconTheme.of(context).color ?? JourneyColors.of(context).muted)),
  );
}

class _TabIconPainter extends CustomPainter {
  _TabIconPainter(this.icon, this.color);
  final JourneyIcon icon;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (icon) {
      case JourneyIcon.home:
        canvas.drawCircle(const Offset(12, 12), 9, p);
        canvas.drawPath(_poly([15.5, 8.5, 13.5, 13.5, 8.5, 15.5, 10.5, 10.5]), p);
      case JourneyIcon.book:
        canvas.drawPath(
          Path()
            ..moveTo(3, 5.5)
            ..cubicTo(6, 4.5, 9, 4.8, 12, 6.5)
            ..cubicTo(15, 4.8, 18, 4.5, 21, 5.5)
            ..lineTo(21, 18.5)
            ..cubicTo(18, 17.5, 15, 17.8, 12, 19.5)
            ..cubicTo(9, 17.8, 6, 17.5, 3, 18.5)
            ..close()
            ..moveTo(12, 6.5)
            ..lineTo(12, 19.5),
          p,
        );
      case JourneyIcon.record:
        canvas.drawPath(_poly([2.5, 19, 9, 8, 12.5, 13, 15.5, 9.5, 21.5, 19]), p);
      case JourneyIcon.settings:
        canvas.drawLine(const Offset(12, 3), const Offset(12, 21), p);
        canvas.drawPath(_poly([5, 6, 17, 6, 19.5, 8.5, 17, 11, 5, 11]), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TabIconPainter old) => old.icon != icon || old.color != color;
}

/// ホームの試験までの道（UI設計 v0.3 §3、D-052）。
///
/// 開いた時に登山者が前の日の場所から今日の場所まで歩き、今日の足あと・旗が増えるとその場で現れる。
/// 「アニメーションを減らす」が有効なら動かさずに描く。
class JourneyTrailView extends StatefulWidget {
  const JourneyTrailView({super.key, required this.trail});
  final Trail trail;
  @override
  State<JourneyTrailView> createState() => _JourneyTrailViewState();
}

class _JourneyTrailViewState extends State<JourneyTrailView> with TickerProviderStateMixin {
  late final AnimationController _walk = AnimationController(vsync: this);
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  double _from = 0, _to = 0;
  int _popFromAttempted = 0, _popFromCheckpoints = 0;
  bool _started = false;

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final t = widget.trail;
    _popFromAttempted = t.today.attempted;
    _popFromCheckpoints = t.today.checkpoints;
    _walkTo(t.todayIndex.toDouble(), from: t.todayIndex > 0 ? t.todayIndex - 1.0 : 0);
  }

  void _walkTo(double to, {required double from}) {
    _from = from;
    _to = to;
    if (_still || from == to) {
      _walk.value = 1;
      return;
    }
    final days = (to - from).abs();
    _walk.duration = Duration(milliseconds: (700 + days * 180).clamp(700, 2200).round());
    _walk.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant JourneyTrailView old) {
    super.didUpdateWidget(old);
    final a = old.trail, b = widget.trail;
    if (a.todayIndex != b.todayIndex || a.totalDays != b.totalDays) {
      _popFromAttempted = b.today.attempted;
      _popFromCheckpoints = b.today.checkpoints;
      _walkTo(b.todayIndex.toDouble(), from: _current);
      return;
    }
    if (b.today.attempted > a.today.attempted || b.today.checkpoints > a.today.checkpoints) {
      _popFromAttempted = a.today.attempted;
      _popFromCheckpoints = a.today.checkpoints;
      _still ? _pop.value = 1 : _pop.forward(from: 0);
    }
  }

  double get _current => _from + (_to - _from) * Curves.easeInOut.transform(_walk.value);

  @override
  void dispose() {
    _walk.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 360 / 380,
      child: AnimatedBuilder(
        animation: Listenable.merge([_walk, _pop]),
        builder: (context, _) => CustomPaint(
          painter: TrailPainter(
            colors: JourneyColors.of(context),
            trail: widget.trail,
            climber: _current,
            // 歩いている間は小さく跳ねる
            bounce: _walk.isAnimating ? (math.sin(_walk.value * math.pi * 2 * (_to - _from).abs().clamp(1, 6)).abs() * 2.5) : 0,
            pop: Curves.elasticOut.transform(_pop.value),
            popFromAttempted: _popFromAttempted,
            popFromCheckpoints: _popFromCheckpoints,
          ),
        ),
      ),
    ),
  );
}

class TrailPainter extends CustomPainter {
  TrailPainter({
    required this.colors,
    required this.trail,
    required this.climber,
    this.bounce = 0,
    this.pop = 1,
    this.popFromAttempted = 0,
    this.popFromCheckpoints = 0,
  });

  final JourneyColors colors;
  final Trail trail;

  /// 登山者の場所（区間の番号。小数で歩く途中）。
  final double climber;
  final double bounce, pop;

  /// 今日の足あと・旗のうち、この数より後のものを [pop] の大きさで描く。
  final int popFromAttempted, popFromCheckpoints;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360);
    final c = colors;
    paintJourneyMountains(canvas, c);
    final metric = roadPath().computeMetrics().first;
    final len = metric.length;
    final total = trail.totalDays < 1 ? 1 : trail.totalDays;
    double at(num i) => (len * i / total).clamp(0, len).toDouble();
    Offset pos(double d) => metric.getTangentForOffset(d)!.position;
    Offset normal(double d) {
      final v = metric.getTangentForOffset(d)!.vector;
      return Offset(-v.dy, v.dx);
    }

    // これから・何もしなかった日：点線
    final dash = Paint()
      ..color = c.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var d = 0.0; d < len; d += 8) {
      canvas.drawPath(metric.extractPath(d, (d + 1.5).clamp(0, len).toDouble()), dash);
    }

    final walked = Paint()
      ..color = c.verm
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.butt;
    final foot = Paint()..color = c.verm;
    for (var i = 0; i < trail.days.length; i++) {
      final day = trail.days[i];
      final isToday = i == trail.days.length - 1;
      var s = at(i), e = at(i + 1);
      if (e - s < 1) s = (e - 1).clamp(0, len).toDouble();
      // 解いた日：朱の区間
      if (day.attempted > 0) canvas.drawPath(metric.extractPath(s, e), walked);
      // 足あと（1区間に3つまで）
      final n = math.min(day.attempted, 3);
      for (var k = 0; k < n; k++) {
        final d = s + (e - s) * (k + .5) / n;
        final scale = isToday && k >= math.min(popFromAttempted, 3) ? pop : 1.0;
        if (scale <= 0) continue;
        final side = (k.isEven ? -1 : 1) * (isToday ? 5.5 : 4.0);
        final p = pos(d) + normal(d) * side;
        final w = (isToday ? 2.6 : 1.8) * scale, h = (isToday ? 3.6 : 2.5) * scale;
        canvas.drawOval(Rect.fromCenter(center: p, width: w * 2, height: h * 2), foot);
      }
      // 旗（チェックポイントした日、1日1本）
      if (day.checkpoints > 0) {
        final scale = isToday && popFromCheckpoints == 0 ? pop : 1.0;
        if (scale > 0) _flag(canvas, pos((s + e) / 2) + normal((s + e) / 2) * (isToday ? 13 : 10), (isToday ? 16 : 10) * scale);
      }
    }

    // 山頂の旗（試験日）
    if (trail.hasSummit) {
      canvas.drawLine(const Offset(268, 97), const Offset(268, 58), Paint()..color = c.ink..strokeWidth = 2.2..strokeCap = StrokeCap.round);
      canvas.drawPath(
        Path()
          ..moveTo(269, 59)
          ..cubicTo(277, 56, 284, 65, 297, 62)
          ..lineTo(292, 75)
          ..cubicTo(282, 78, 277, 70, 269, 77)
          ..close(),
        Paint()..color = c.verm,
      );
    }

    // 登山者
    final p = pos(at(climber)) - Offset(0, bounce);
    canvas.drawCircle(p + const Offset(0, 1.5), 10, Paint()..color = c.cast..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.drawCircle(p, 10.5, Paint()..color = c.dot);
    canvas.drawCircle(p, 7.5, Paint()..color = c.verm);
    canvas.restore();
  }

  void _flag(Canvas canvas, Offset foot, double h) {
    final c = colors;
    canvas.drawLine(foot, foot - Offset(0, h), Paint()..color = c.ink..strokeWidth = h > 12 ? 1.6 : 1.2..strokeCap = StrokeCap.round);
    final w = h * .6, top = foot - Offset(0, h);
    canvas.drawPath(
      Path()
        ..moveTo(top.dx + .6, top.dy)
        ..lineTo(top.dx + w, top.dy)
        ..lineTo(top.dx + w * .7, top.dy + h * .19)
        ..lineTo(top.dx + w, top.dy + h * .38)
        ..lineTo(top.dx + .6, top.dy + h * .38)
        ..close(),
      Paint()..color = c.moss,
    );
  }

  @override
  bool shouldRepaint(TrailPainter old) =>
      old.climber != climber || old.pop != pop || old.bounce != bounce || old.trail != trail || old.colors != colors;
}
