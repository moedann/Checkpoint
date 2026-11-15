import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 切符（§3.3）。左の控えに山の印かステージ番号、点線で区切る。
class JourneyTicket extends StatelessWidget {
  const JourneyTicket({super.key, required this.stub, required this.child, this.onTap, this.dimmed = false});
  final Widget stub;
  final Widget child;
  final VoidCallback? onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final radius = BorderRadius.circular(journeyRadius);
    return Opacity(
      opacity: dimmed ? .75 : 1,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: c.line, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 64, child: Center(child: stub)),
                CustomPaint(size: const Size(1.5, double.infinity), painter: _DashedLine(c.line)),
                Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedLine extends CustomPainter {
  _DashedLine(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = size.width;
    for (var y = 0.0; y < size.height; y += 7) {
      canvas.drawLine(Offset(size.width / 2, y), Offset(size.width / 2, (y + 4).clamp(0, size.height)), p);
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => old.color != color;
}

/// 帯：灰＝取り組んだ、朱＝理解できた（§5.3）。
class TwoToneBar extends StatelessWidget {
  const TwoToneBar({super.key, required this.total, required this.attempted, required this.understood});
  final int total, attempted, understood;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    double f(int v) => total == 0 ? 0 : (v / total).clamp(0, 1).toDouble();
    return Semantics(
      label: '理解できた $understood、取り組んだ $attempted、全 $total 問',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: c.hair)),
              FractionallySizedBox(widthFactor: f(attempted), child: ColoredBox(color: c.line)),
              FractionallySizedBox(widthFactor: f(understood), child: ColoredBox(color: c.verm)),
            ],
          ),
        ),
      ),
    );
  }
}

enum Footprint { understood, attempted, upcoming }

/// 足あとの帯（C-2）。朱＝理解できた、灰＝取り組んだ、白＝これから。
class FootprintTrail extends StatelessWidget {
  const FootprintTrail({super.key, required this.steps, this.currentIndex});
  final List<Footprint> steps;
  final int? currentIndex;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      if (i > 0) {
        final done = steps[i] != Footprint.upcoming;
        children.add(
          Expanded(
            child: done
                ? Container(height: 3, color: c.verm)
                : CustomPaint(size: const Size(double.infinity, 2), painter: _DashedH(c.line)),
          ),
        );
      }
      final s = steps[i];
      children.add(
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.dot,
            border: Border.all(color: c.ink, width: 2),
            boxShadow: i == currentIndex ? [BoxShadow(color: c.card, spreadRadius: 4)] : null,
          ),
          child: s == Footprint.upcoming
              ? null
              : Padding(
                  padding: const EdgeInsets.all(1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(shape: BoxShape.circle, color: s == Footprint.understood ? c.verm : c.line),
                  ),
                ),
        ),
      );
    }
    return ExcludeSemantics(child: Row(children: children));
  }
}

class _DashedH extends CustomPainter {
  _DashedH(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height / 2), Offset((x + 3).clamp(0, size.width), size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(_DashedH old) => old.color != color;
}

/// カード（1px hair）。[sand] で情報の面（枠なし）。
class JourneyCard extends StatelessWidget {
  const JourneyCard({super.key, required this.child, this.sand = false, this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12)});
  final Widget child;
  final bool sand;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    // Material にして、中の ListTile・InkWell の押した表示が見えるようにする。
    return Material(
      color: sand ? c.sand : c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(journeyRadius),
        side: sand ? BorderSide.none : BorderSide(color: c.hair),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(width: double.infinity, child: Padding(padding: padding, child: child)),
    );
  }
}

/// 小見出し（caption、muted）。
class Caption extends StatelessWidget {
  const Caption(this.text, {super.key, this.align});
  final String text;
  final TextAlign? align;
  @override
  Widget build(BuildContext context) => Text(text, textAlign: align, style: Theme.of(context).textTheme.bodySmall);
}
