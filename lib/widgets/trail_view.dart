import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../journey.dart';
import '../theme/app_theme.dart';

/// ホームの試験までの道（UI設計 v0.3 rev3、D-055）。
///
/// 自分の目線で道の先を見る絵（一人称）。試験が近づくほど山に近づき、麓からつづら折りを登り、
/// 試験の日に山頂に着く。足元には今日の足あと・旗だけを描く。全体は右上の小さな地図から開く。
/// 開いた時は前の日の場所から今日の場所まで歩き、今日の足あと・旗が増えるとその場で現れる。
/// 「アニメーションを減らす」が有効なら動かさずに描く。
class JourneyTrailView extends StatefulWidget {
  const JourneyTrailView({super.key, required this.trail});
  final Trail trail;
  @override
  State<JourneyTrailView> createState() => _JourneyTrailViewState();
}

class _JourneyTrailViewState extends State<JourneyTrailView> with TickerProviderStateMixin {
  late final AnimationController _walk = AnimationController(vsync: this, value: 1);
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 480), value: 1);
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
    if (_still || from == to || !widget.trail.hasSummit) {
      _walk.value = 1;
      return;
    }
    final days = (to - from).abs();
    _walk.duration = Duration(milliseconds: (900 + days * 200).clamp(900, 2400).round());
    _walk.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant JourneyTrailView old) {
    super.didUpdateWidget(old);
    final a = old.trail, b = widget.trail;
    if (a.todayIndex != b.todayIndex || a.totalDays != b.totalDays) {
      _popFromAttempted = 0;
      _popFromCheckpoints = 0;
      _walkTo(b.todayIndex.toDouble(), from: _position);
      return;
    }
    if (b.today.attempted > a.today.attempted || b.today.checkpoints > a.today.checkpoints) {
      _popFromAttempted = a.today.attempted;
      _popFromCheckpoints = a.today.checkpoints;
      _still ? _pop.value = 1 : _pop.forward(from: 0);
    }
  }

  double get _position => _from + (_to - _from) * Curves.easeInOut.transform(_walk.value);

  @override
  void dispose() {
    _walk.dispose();
    _pop.dispose();
    super.dispose();
  }

  void _openMap() => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TrailMapScreen(trail: widget.trail)));

  @override
  Widget build(BuildContext context) {
    final t = widget.trail;
    final c = JourneyColors.of(context);
    final text = Theme.of(context).textTheme;
    final atSummit = t.hasSummit && t.todayIndex >= t.totalDays;
    final label = [
      if (t.hasSummit && !atSummit) 'いま${t.todayIndex + 1}日目、全部で${t.totalDays + 1}日',
      if (atSummit) '山頂、試験の日',
      '今日 足あと${t.today.attempted}、旗${t.today.checkpoints}',
    ].join('。');
    return Semantics(
      container: true,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: AspectRatio(
          aspectRatio: 360 / 300,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_walk, _pop]),
                  builder: (context, _) => CustomPaint(
                    painter: FirstPersonPainter(
                      colors: c,
                      position: t.hasSummit ? _position : 0,
                      total: t.totalDays,
                      hasSummit: t.hasSummit,
                      attempted: t.today.attempted,
                      checkpoints: t.today.checkpoints,
                      // 歩いている間は今日の印を描かず、着いてから出す
                      showMarks: !_walk.isAnimating,
                      pop: Curves.elasticOut.transform(_pop.value),
                      popFromAttempted: _popFromAttempted,
                      popFromCheckpoints: _popFromCheckpoints,
                    ),
                  ),
                ),
              ),
              if (t.hasSummit && !atSummit)
                Positioned(
                  left: 10,
                  top: 10,
                  child: ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 3, 12, 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 9, height: 9, decoration: BoxDecoration(color: c.verm, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text.rich(
                              TextSpan(
                                style: text.bodySmall?.copyWith(color: c.ink),
                                children: [
                                  const TextSpan(text: 'いま '),
                                  TextSpan(text: '${t.todayIndex + 1}日目', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  TextSpan(text: ' / ${t.totalDays + 1}日'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (t.hasSummit)
                Positioned(
                  right: 8,
                  top: 8,
                  width: 92,
                  child: Semantics(
                    button: true,
                    label: '全体の道を開く',
                    child: Material(
                      color: c.card.withValues(alpha: .92),
                      borderRadius: BorderRadius.circular(12),
                      elevation: 2,
                      child: InkWell(
                        key: const ValueKey('trail_map'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: _openMap,
                        child: ExcludeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(5, 5, 5, 3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AspectRatio(aspectRatio: 360 / 420, child: CustomPaint(painter: TrailMapPainter(colors: c, trail: t, mini: true))),
                                Text('全体を見る', style: TextStyle(fontSize: 9, color: c.muted)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _md(DateTime d) => '${d.month}月${d.day}日';

double _sm(double a, double b, double x) {
  final v = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return v * v * (3 - 2 * v);
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// 何日先かを道の位置（0＝画面の下の外、1＝道の終わり）に。近い日ほど間を大きくとる。
double _tOf(double d) => .2 + .8 * (1 - 1 / (1 + d / 4));

double _tri(double x) {
  x = x - x.floorToDouble();
  return x < .5 ? 4 * x - 1 : 3 - 4 * x;
}

/// 一人称の道の中心線。平地はゆるく曲がり（世界の距離で決まるので、歩くと曲がりが手前へ流れる）、
/// 斜面ではつづら折りになる（登るほど折り返しが手前へ降りてくる）。
class _Road {
  _Road(this.end, this.pos, this.climb, this.last);
  final Offset end;
  final double pos, climb;

  /// 最後の登り（0〜1）。山頂が目の前に来るほど 1。
  final double last;

  Offset at(double t) {
    const x0 = 175.0, y0 = 340.0;
    final y = y0 - (y0 - end.dy) * (1 - math.pow(1 - t, 1.25));
    var x = x0 + (end.dx - x0) * math.pow(t, .85);
    final far = math.pow(1 - t, 1.2).toDouble(), near = math.min(1.0, t * 3);
    final dist = pos + (1 / (1 - math.min(t, .999)) - 1) * 4;
    x += (1 - climb) * far * near * (150 * math.sin(dist * .22 + 1.3) + 50 * math.sin(dist * .61));
    x += climb * near * (18 + 70 * (1 - t)) * (1 - .6 * last) * _tri(t * _lerp(3.5, 1.2, last) - pos * .35);
    return Offset(x, y);
  }

  double width(double t) => (120 - 50 * climb) * math.pow(1 - t, 2.4) + _lerp(2, 22, last);

  Offset normal(double t) {
    final a = at(math.max(0, t - .005)), b = at(math.min(1, t + .005));
    final d = b - a;
    final l = d.distance == 0 ? 1.0 : d.distance;
    return Offset(-d.dy / l, d.dx / l);
  }

  Offset side(double t, double s) => at(t) + normal(t) * (width(t) / 2 * s);
}

class FirstPersonPainter extends CustomPainter {
  FirstPersonPainter({
    required this.colors,
    required this.position,
    required this.total,
    required this.hasSummit,
    required this.attempted,
    required this.checkpoints,
    this.showMarks = true,
    this.pop = 1,
    this.popFromAttempted = 0,
    this.popFromCheckpoints = 0,
  });

  final JourneyColors colors;

  /// ふもとから歩いた日数（小数で歩く途中を表す）。
  final double position;
  final int total;
  final bool hasSummit;
  final int attempted, checkpoints;
  final bool showMarks;
  final double pop;
  final int popFromAttempted, popFromCheckpoints;

  static const _h = 170.0; // 目の高さ（地平線）
  static const _mt = [Offset(140, 194), Offset(196, 112), Offset(232, 58), Offset(262, 102), Offset(306, 150), Offset(340, 194)];
  static const _ms = [Offset(232, 58), Offset(262, 102), Offset(306, 150), Offset(340, 194), Offset(244, 194), Offset(238, 120)];
  static const _ridge = [
    Offset(0, 176), Offset(34, 150), Offset(70, 162), Offset(118, 128), Offset(160, 156), Offset(196, 140),
    Offset(214, 150), Offset(280, 122), Offset(330, 150), Offset(360, 140), Offset(360, 200), Offset(0, 200),
  ];

  bool get _dark => colors.paper.computeLuminance() < .3;
  Color get _roadColor => _dark ? Color.lerp(colors.m1, colors.ink, .2)! : const Color(0xFFF9F2E2);
  Color get _sky2 => Color.lerp(colors.teal, _dark ? colors.m2 : colors.m3, .55)!;

  Path _poly(Iterable<Offset> pts) => Path()..addPolygon(pts.toList(), true);

  void _text(Canvas canvas, String s, Offset center, double size, {FontWeight weight = FontWeight.w500}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: colors.ink, fontWeight: weight)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  double _textWidth(String s, double size) =>
      (TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size)), textDirection: TextDirection.ltr)..layout()).width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 360, size.height / 300);
    if (hasSummit && position >= total) {
      _summit(canvas);
    } else {
      _road(canvas);
    }
    canvas.restore();
  }

  void _sky(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 360, 300),
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [colors.teal2, _sky2], stops: const [0, .75]).createShader(const Rect.fromLTWH(0, 0, 360, 300)),
    );
  }

  void _summit(Canvas canvas) {
    _sky(canvas);
    canvas.drawCircle(const Offset(290, 70), 22, Paint()..color = colors.card.withValues(alpha: .85));
    final cloud = Paint()..color = colors.m4.withValues(alpha: .95);
    for (final e in const [[40.0, 170.0, 70.0, 14.0], [150.0, 178.0, 90.0, 16.0], [280.0, 172.0, 80.0, 13.0], [90.0, 196.0, 110.0, 18.0], [240.0, 200.0, 120.0, 18.0]]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(e[0], e[1]), width: e[2] * 2, height: e[3] * 2), cloud);
    }
    canvas.drawRect(const Rect.fromLTWH(0, 196, 360, 30), Paint()..color = colors.m4);
    canvas.drawPath(_poly(const [Offset(0, 300), Offset(0, 250), Offset(70, 232), Offset(150, 214), Offset(190, 206), Offset(230, 214), Offset(300, 236), Offset(360, 248), Offset(360, 300)]), Paint()..color = colors.m1);
    canvas.drawPath(_poly(const [Offset(190, 206), Offset(230, 214), Offset(300, 236), Offset(360, 248), Offset(360, 300), Offset(210, 300)]), Paint()..color = colors.m1b);
    canvas.drawLine(const Offset(190, 208), const Offset(190, 120), Paint()..color = colors.ink..strokeWidth = 3);
    canvas.drawPath(_poly(const [Offset(190, 120), Offset(142, 134), Offset(190, 148)]), Paint()..color = colors.verm);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(96, 248, 168, 34), const Radius.circular(17)), Paint()..color = colors.card);
    _text(canvas, '山頂・試験の日', const Offset(180, 265), 15, weight: FontWeight.w700);
  }

  void _road(Canvas canvas) {
    final c = colors;
    final p = hasSummit && total > 0 ? (position / total).clamp(0.0, 1.0) : .12;
    final k = 1 / (1 - .82 * p), k2 = 1 / (1 - .3 * p);
    Offset tr(Offset q) => Offset(236 + (q.dx - 236) * k, _h + (q.dy - _h) * k);
    final peak = tr(const Offset(232, 58));
    // 最後の登り：残りが少なくなるほど山頂が目の高さへ降りてきて、旗が大きくなる（最終日の前日に旗の目の前）
    final last = hasSummit ? _sm(.7, 1, p) : 0.0;
    // 残り日数が1日・2日の差もはっきり出す（残りが少ないほど一気に近づく）
    final leftDays = math.max(0.0, total - position);
    final near = hasSummit ? last / (1 + leftDays) : 0.0;
    final tilt = math.max(0.0, _lerp(46, 190, last) + 70 * near - peak.dy); // 山頂が画面から出ないよう、見上げる
    Offset tt(Offset q) => tr(q) + Offset(0, tilt);
    final baseY = _h + (194 - _h) * k + tilt;

    _sky(canvas);
    canvas.drawPath(_poly(_ridge.map((q) => Offset(180 + (q.dx - 180) * k2, _h + (q.dy - _h) * k2 + tilt))), Paint()..color = c.m1b);
    canvas.drawPath(
      Path()
        ..moveTo(0, 196 + tilt)
        ..quadraticBezierTo(90, 182 + tilt, 170, 192 + tilt)
        ..quadraticBezierTo(250, 202 + tilt, 360, 188 + tilt)
        ..lineTo(360, 300)
        ..lineTo(0, 300)
        ..close(),
      Paint()..color = c.m2,
    );
    if (last > 0) {
      final cloudY = _lerp(330, 236, last);
      final cloud = Paint()..color = c.m4.withValues(alpha: .95 * last);
      canvas.drawRect(Rect.fromLTWH(0, cloudY, 360, 300), cloud);
      for (final e in const [[30.0, -10.0, 80.0, 16.0], [150.0, -4.0, 100.0, 18.0], [290.0, -12.0, 90.0, 15.0]]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(e[0], cloudY + e[1]), width: e[2] * 2, height: e[3] * 2), cloud);
      }
    }
    final mt = _mt.map(tt).toList();
    canvas.drawPath(_poly([...mt, Offset(mt.last.dx, 900), Offset(mt.first.dx, 900)]), Paint()..color = c.m1);
    final ms = _ms.map(tt).toList();
    canvas.drawPath(_poly([...ms, Offset(ms[4].dx, 900)]), Paint()..color = c.m1b);
    final pk = peak + Offset(0, tilt);
    // 手前の平地は麓より手前（下）にだけ描く。麓が画面の下へ抜けると平地も無くなる
    double gy(double y) => math.max(y + tilt, baseY - 4);
    void ground(List<double> ys, List<double> xs, Color color) {
      final p0 = Offset(0, gy(ys[0])), c1 = Offset(xs[0], gy(ys[1])), p1 = Offset(xs[1], gy(ys[2])), p2 = Offset(360, gy(ys[3]));
      final c2 = p1 * 2 - c1;
      canvas.drawPath(
        Path()
          ..moveTo(p0.dx, p0.dy)
          ..quadraticBezierTo(c1.dx, c1.dy, p1.dx, p1.dy)
          ..quadraticBezierTo(c2.dx, c2.dy, p2.dx, p2.dy)
          ..lineTo(360, 340)
          ..lineTo(0, 340)
          ..close(),
        Paint()..color = color,
      );
    }

    ground(const [226, 206, 222, 214], const [110, 200], c.m3);
    ground(const [262, 246, 258, 250], const [80, 160], c.m4);

    // 道：麓までは平地を、麓が近づくと山の斜面を山頂へ向かう（日数でなく見え方で決めるので、つなぎ目が出ない）
    final climb0 = _sm(245, 350, baseY);
    final base = Offset(236, math.min(baseY, 900));
    final need = base.dy > 215 ? (base.dy - 215) / (base.dy - pk.dy) : 0.0;
    final f = math.min(.94, math.max(climb0 * .94, need));
    final end0 = Offset(_lerp(base.dx, pk.dx, f), _lerp(base.dy, pk.dy + 6, f));
    final end = Offset.lerp(end0, pk + const Offset(0, 2), last)!;
    final lastNear = near;
    final climb = f / .94;
    final road = _Road(end, position, climb, math.min(1.0, last * .7 + lastNear * .6));
    const n = 90;
    final pts = [for (var i = 0; i <= n; i++) road.at(i / n)];
    for (final pass in [(c.hair, 3.0), (_roadColor, 0.0)]) {
      final paint = Paint()
        ..color = pass.$1
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var i = n - 1; i >= 0; i--) {
        paint.strokeWidth = road.width(i / n) + pass.$2;
        canvas.drawLine(pts[i], pts[i + 1], paint);
      }
    }

    // 道ばたの木（平地）と岩（斜面）。世界の距離に置き、歩くと手前へ流れて通り過ぎる
    final sideUntil = hasSummit ? math.min(position + 40, total - 0.8) : position + 40;
    for (var d0 = position.floorToDouble() - 1; d0 < sideUntil; d0 += 1.7) {
      final t0 = _tOf(d0 - position);
      if (t0 < .2 || t0 > .95) continue;
      var r = math.sin(d0 * 12.9898) * 43758.5453;
      r = r - r.floorToDouble();
      final q = road.side(t0, (r < .5 ? -1 : 1) * (1.5 + r));
      final sz = math.pow(1 - t0, 1.4) * 22 + 1.5;
      if (climb < .5) {
        final a = 1 - climb * 2;
        canvas.drawCircle(q - Offset(0, sz * .6), sz * .7, Paint()..color = c.moss.withValues(alpha: a));
        canvas.drawCircle(q + Offset(sz * .45, -sz * .45), sz * .5, Paint()..color = c.moss2.withValues(alpha: a));
      } else {
        canvas.drawPath(
          _poly([q - Offset(sz * .8, 0), q + Offset(-sz * .3, -sz * .7), q + Offset(sz * .5, -sz * .5), q + Offset(sz * .9, 0)]),
          Paint()..color = c.line.withValues(alpha: (climb - .5) * 2),
        );
      }
    }

    if (hasSummit) {
      final g = 1 + 2.6 * last + 3 * near;
      canvas.drawLine(pk + const Offset(0, 2), pk - Offset(0, 26 * g), Paint()..color = c.ink..strokeWidth = 1.6 + 1.6 * last);
      // 旗の向き：画面の上の方にある間は右（左上の札を避ける）、降りてきて大きくなったら左（右上の地図を避ける）
      final dir = pk.dy - 26 * g > 44 ? -1.0 : 1.0;
      canvas.drawPath(_poly([pk - Offset(0, 26 * g), pk + Offset(18 * g * dir, -21 * g), pk - Offset(0, 15 * g)]), Paint()..color = c.verm);
    }

    // 道しるべ：明日・1週間後・1か月後（試験より先のものは立てない）
    final day = position.floor();
    final shift = position - day;
    for (final m in const [(30, '1か月後'), (7, '1週間後'), (1, '明日')]) {
      if (!hasSummit || m.$1 < total - day) _post(canvas, road, _tOf(m.$1 - shift), m.$2);
    }

    if (!showMarks) return;
    // 今日の足あと（解いた問題）と旗（チェックポイント）
    final feet = math.min(10, attempted);
    for (var i = 0; i < feet; i++) {
      final t = .34 + i * .018;
      final s = math.pow(1 - t, 1.5).toDouble() * (i >= popFromAttempted ? pop : 1);
      if (s <= 0) continue;
      final o = road.width(t) * .12 * (i.isOdd ? 1 : -1);
      final center = road.at(t) + road.normal(t) * o;
      canvas.drawOval(Rect.fromCenter(center: center, width: (6 * s + 1) * 2, height: (3.4 * s + .6) * 2), Paint()..color = c.verm.withValues(alpha: .9));
    }
    final flags = math.min(3, checkpoints);
    for (var j = 0; j < flags; j++) {
      final t = .42 + j * .03;
      final foot = road.side(t, -1.15 - j * .18);
      final s = math.pow(1 - t, 1.3).toDouble() * (j >= popFromCheckpoints ? pop : 1);
      if (s <= 0) continue;
      final h = 34 * s + 4;
      canvas.drawLine(foot, foot - Offset(0, h), Paint()..color = c.ink..strokeWidth = 1.6 * s + .5);
      canvas.drawPath(_poly([foot - Offset(0, h), foot + Offset(16 * s + 2, -h + 5 * s + 1), foot + Offset(0, -h + 10 * s + 2)]), Paint()..color = c.moss);
    }
  }

  void _post(Canvas canvas, _Road road, double t, String label) {
    if (t >= .97 || t < 0) return;
    final p = road.side(t, 1.25);
    final s = math.pow(1 - t, 1.25).toDouble();
    final h = 64 * s + 5;
    canvas.drawLine(p, p - Offset(0, h), Paint()..color = colors.line..strokeWidth = math.max(.8, 2.4 * s));
    final fs = 13 * s + 2;
    if (fs < 6.5) return;
    final bw = _textWidth(label, fs) + 10 * s + 4;
    final rect = Rect.fromLTWH(p.dx - 2 * s, p.dy - h - fs * .2, bw, fs * 1.5);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(3 * s + 1));
    canvas.drawRRect(rr, Paint()..color = colors.card);
    canvas.drawRRect(rr, Paint()..color = colors.line..style = PaintingStyle.stroke..strokeWidth = .8);
    _text(canvas, label, rect.center, fs);
  }

  @override
  bool shouldRepaint(FirstPersonPainter old) =>
      old.position != position ||
      old.total != total ||
      old.hasSummit != hasSummit ||
      old.attempted != attempted ||
      old.checkpoints != checkpoints ||
      old.showMarks != showMarks ||
      old.pop != pop ||
      old.popFromAttempted != popFromAttempted ||
      old.popFromCheckpoints != popFromCheckpoints ||
      old.colors != colors;
}

/// ふもとから山頂までの全体図（三人称）。線1本と「いまここ」だけ。勉強した日は点の大きさで表す。
class TrailMapPainter extends CustomPainter {
  TrailMapPainter({required this.colors, required this.trail, this.mini = false});
  final JourneyColors colors;
  final Trail trail;
  final bool mini;

  static Path route() => Path()
    ..moveTo(44, 396)
    ..cubicTo(130, 384, 220, 370, 238, 342)
    ..cubicTo(256, 314, 130, 304, 118, 274)
    ..cubicTo(106, 244, 262, 244, 274, 206)
    ..cubicTo(286, 168, 184, 166, 192, 134)
    ..cubicTo(200, 102, 252, 98, 252, 66);

  void _label(Canvas canvas, String s, Offset at, double size, Color color, {FontWeight weight = FontWeight.w400}) {
    (TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: weight)), textDirection: TextDirection.ltr)..layout()).paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 360, size.height / 420);
    canvas.drawPath(Path()..addPolygon(const [Offset(0, 420), Offset(0, 300), Offset(60, 250), Offset(110, 270), Offset(170, 170), Offset(252, 58), Offset(300, 140), Offset(340, 200), Offset(360, 190), Offset(360, 420)], true), Paint()..color = c.m1);
    canvas.drawPath(Path()..addPolygon(const [Offset(252, 58), Offset(300, 140), Offset(340, 200), Offset(360, 190), Offset(360, 420), Offset(250, 420), Offset(270, 200)], true), Paint()..color = c.m1b);
    canvas.drawPath(
      Path()
        ..moveTo(0, 420)
        ..lineTo(0, 350)
        ..quadraticBezierTo(120, 330, 220, 350)
        ..quadraticBezierTo(320, 370, 360, 340)
        ..lineTo(360, 420)
        ..close(),
      Paint()..color = c.m3,
    );
    final path = route();
    final metric = path.computeMetrics().first;
    final len = metric.length;
    final total = math.max(1, trail.totalDays);
    final f = (trail.todayIndex / total).clamp(0.0, 1.0);
    Offset pt(int d) => metric.getTangentForOffset(len * (d / total).clamp(0.0, 1.0))!.position;

    if (mini) {
      canvas.drawPath(path, Paint()..color = c.line.withValues(alpha: .5)..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round);
    } else {
      final dash = Paint()..color = c.line..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeCap = StrokeCap.round;
      for (var d = 0.0; d < len; d += 11) {
        canvas.drawPath(metric.extractPath(d, math.min(len, d + 5)), dash);
      }
    }
    canvas.drawPath(metric.extractPath(0, len * f), Paint()..color = c.verm..style = PaintingStyle.stroke..strokeWidth = mini ? 10 : 4..strokeCap = StrokeCap.round);
    canvas.drawLine(const Offset(252, 66), const Offset(252, 40), Paint()..color = c.ink..strokeWidth = mini ? 5 : 1.6);
    canvas.drawPath(Path()..addPolygon(const [Offset(252, 40), Offset(274, 46), Offset(252, 53)], true), Paint()..color = c.verm);

    if (!mini) {
      final step = math.max(1, (total / 7 / 8).ceil()) * 7;
      for (var d = step; d < total; d += step) {
        final q = pt(d);
        canvas.drawCircle(q, 2.2, Paint()..color = c.line);
        _label(canvas, '${d ~/ 7}週', q + const Offset(7, -6), 10, c.muted);
      }
      for (var d = 0; d < trail.days.length && d <= total; d++) {
        final n = trail.days[d].attempted;
        if (n == 0) continue;
        canvas.drawCircle(pt(d), 2.5 + math.sqrt(n) * 1.8, Paint()..color = c.verm.withValues(alpha: .35));
      }
      _label(canvas, 'ふもと ${_md(trail.start)}', pt(0) + const Offset(-4, 8), 10, c.muted);
      _label(canvas, '試験 ${_md(trail.start.add(Duration(days: trail.totalDays)))}', const Offset(176, 22), 11, c.ink, weight: FontWeight.w700);
    }
    final me = pt(trail.todayIndex);
    canvas.drawCircle(me, mini ? 22 : 9, Paint()..color = c.verm.withValues(alpha: .22));
    canvas.drawCircle(me, mini ? 13 : 5.5, Paint()..color = c.verm);
    canvas.drawCircle(me, mini ? 13 : 5.5, Paint()..color = c.card..style = PaintingStyle.stroke..strokeWidth = mini ? 5 : 2);
    if (!mini) {
      final label = trail.todayIndex >= total ? '山頂' : '今日 ${trail.todayIndex + 1}日目';
      final tp = TextPainter(text: TextSpan(text: label, style: TextStyle(fontSize: 12, color: c.paper, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout();
      final w = tp.width + 24;
      final bx = (me.dx - w / 2).clamp(6.0, 354 - w), by = me.dy - 44;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bx, by, w, 28), const Radius.circular(14)), Paint()..color = c.ink);
      canvas.drawPath(Path()..addPolygon([Offset(me.dx - 6, by + 27), Offset(me.dx + 6, by + 27), Offset(me.dx, by + 35)], true), Paint()..color = c.ink);
      tp.paint(canvas, Offset(bx + 12, by + 14 - tp.height / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TrailMapPainter old) => old.trail != trail || old.mini != mini || old.colors != colors;
}

/// 右上の小さな地図をタップして開く「全体の道」。
class TrailMapScreen extends StatelessWidget {
  const TrailMapScreen({super.key, required this.trail});
  final Trail trail;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final text = Theme.of(context).textTheme;
    final studied = trail.days.where((d) => d.attempted > 0).length;
    final flags = trail.days.fold<int>(0, (v, d) => v + d.checkpoints);
    final left = math.max(0, trail.totalDays - trail.todayIndex);
    Widget legend(Widget mark, String s) => Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 4), Text(s, style: text.bodySmall)]);
    Widget stat(String label, String value) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(label, style: text.bodySmall), Text(value, style: headline(20, color: c.ink))],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('全体の道')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Semantics(
            label: 'ふもとから試験日までの道。いま${trail.todayIndex + 1}日目、試験まであと$left日',
            child: ExcludeSemantics(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AspectRatio(aspectRatio: 360 / 420, child: CustomPaint(painter: TrailMapPainter(colors: c, trail: trail))),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              legend(Container(width: 16, height: 3, color: c.verm), '歩いた道'),
              legend(SizedBox(width: 16, child: Divider(color: c.line, thickness: 2)), 'これからの道'),
              legend(Container(width: 8, height: 8, decoration: BoxDecoration(color: c.verm.withValues(alpha: .5), shape: BoxShape.circle)), '勉強した日（大きいほど多く解いた）'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              stat('歩いた', '${trail.todayIndex}日'),
              const SizedBox(width: 8),
              stat('勉強した日', '$studied日'),
              const SizedBox(width: 8),
              stat('旗', '$flags本'),
            ],
          ),
        ],
      ),
    );
  }
}
