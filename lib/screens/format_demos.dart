import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 作問プロンプトの「使う形式」で、各形式の操作を短く見せる例題アニメーション。
/// すべてのカードで1つの繰り返しアニメーション（0→1）を共有し、t から見た目を決める。
/// 端末で「アニメーションを減らす」が有効なら、完成状態の静止画を出す。

class FormatDemo extends StatelessWidget {
  const FormatDemo({super.key, required this.type, required this.animation});
  final String type;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return SizedBox(
      height: 96,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = still ? 0.8 : animation.value;
          return switch (type) {
            'single' => _SingleDemo(t),
            'multiple' => _MultipleDemo(t),
            'input' => _InputDemo(t),
            'table' => _TableDemo(t),
            'order' => _OrderDemo(t),
            'group' => _GroupDemo(t),
            'fill' => _FillDemo(t),
            'passage' => _PassageDemo(t),
            _ => const SizedBox.shrink(),
          };
        },
      ),
    );
  }
}

/// t が [a, b] の間で 0→1 に進む値（それ以外は 0 か 1）。
double _phase(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
double _ease(double v) => Curves.easeInOut.transform(v);

const _small = TextStyle(fontSize: 11, color: checkpointInk, height: 1.2);

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.text, this.highlight = false});
  final Widget leading;
  final String text;
  final bool highlight;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: highlight ? checkpointSoftGreen : checkpointCard,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: highlight ? checkpointGreen : checkpointBorder),
        ),
        child: Row(children: [leading, const SizedBox(width: 6), Expanded(child: Text(text, style: _small, overflow: TextOverflow.ellipsis))]),
      );
}

class _SingleDemo extends StatelessWidget {
  const _SingleDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final picked = t > 0.45;
    Widget radio(bool on) => Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 14, color: on ? checkpointGreen : checkpointMuted);
    return Column(children: [
      _Row(leading: radio(false), text: 'A．SSD'),
      _Row(leading: radio(picked), text: 'B．RAM', highlight: picked),
      _Row(leading: radio(false), text: 'C．HDD'),
    ]);
  }
}

class _MultipleDemo extends StatelessWidget {
  const _MultipleDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    Widget box(bool on) => Icon(on ? Icons.check_box : Icons.check_box_outline_blank, size: 14, color: on ? checkpointGreen : checkpointMuted);
    final a = t > 0.3, c = t > 0.6;
    return Column(children: [
      _Row(leading: box(a), text: '太陽光', highlight: a),
      _Row(leading: box(false), text: '石油'),
      _Row(leading: box(c), text: '風力', highlight: c),
    ]);
  }
}

class _InputDemo extends StatelessWidget {
  const _InputDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    const answer = '56';
    final shown = answer.substring(0, (answer.length * _phase(t, 0.25, 0.6)).floor());
    final caret = t < 0.75 && (t * 8).floor().isEven;
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('8 × 7 ＝', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Container(
            width: 64,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: t > 0.25 ? checkpointGreen : checkpointBorder)),
            child: Text('$shown${caret ? '|' : ''}', style: const TextStyle(fontSize: 15)),
          ),
        ]),
      ),
    );
  }
}

class _TableDemo extends StatelessWidget {
  const _TableDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    Widget cell(String text, {bool header = false, double appear = 1, bool input = false}) => Container(
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: header ? checkpointSoftGreen : (input && appear > 0 ? checkpointSoftGreen : checkpointCard),
            border: Border.all(color: checkpointBorder, width: 0.5),
          ),
          child: Opacity(opacity: appear, child: Text(text, style: _small.copyWith(fontWeight: header ? FontWeight.w700 : FontWeight.w400))),
        );
    return Center(
      child: SizedBox(
        width: 200,
        child: Table(children: [
          TableRow(children: [cell('借方', header: true), cell('金額', header: true)]),
          TableRow(children: [cell('仕入', appear: _phase(t, 0.2, 0.35), input: true), cell('100,000', appear: _phase(t, 0.4, 0.55), input: true)]),
          TableRow(children: [cell('貸方', header: true), cell('金額', header: true)]),
          TableRow(children: [cell('現金', appear: _phase(t, 0.6, 0.75), input: true), cell('100,000', appear: _phase(t, 0.8, 0.9), input: true)]),
        ]),
      ),
    );
  }
}

class _OrderDemo extends StatelessWidget {
  const _OrderDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    // 最初は「設計・要件定義・実装」の順で、要件定義が上へ移動して正しい順になる。
    final p = _ease(_phase(t, 0.3, 0.6));
    const h = 26.0;
    Widget item(String text, double y, {bool moving = false}) => Positioned(
          left: 0,
          right: 0,
          top: y,
          child: _Row(
            leading: Icon(moving ? Icons.arrow_upward : Icons.drag_indicator, size: 14, color: moving ? checkpointGreen : checkpointMuted),
            text: text,
            highlight: moving && p > 0 && p < 1,
          ),
        );
    return Stack(children: [
      item('設計', lerpDouble(0, h, p)!),
      item('要件定義', lerpDouble(h, 0, p)!, moving: true),
      item('実装', h * 2),
    ]);
  }
}

class _GroupDemo extends StatelessWidget {
  const _GroupDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final colW = (w - 8) / 2;
        Widget box(String title, double left) => Positioned(
              left: left,
              top: 0,
              width: colW,
              height: 96,
              child: Container(
                padding: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: checkpointBorder)),
                child: Text(title, textAlign: TextAlign.center, style: _small.copyWith(fontWeight: FontWeight.w700)),
              ),
            );
        Widget chip(String text, Offset from, Offset to, double a, double b) {
          final p = _ease(_phase(t, a, b));
          final o = Offset.lerp(from, to, p)!;
          return Positioned(
            left: o.dx,
            top: o.dy,
            width: colW - 12,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(color: p >= 1 ? checkpointSoftGreen : checkpointCard, borderRadius: BorderRadius.circular(12), border: Border.all(color: checkpointGreen)),
              child: Text(text, textAlign: TextAlign.center, style: _small),
            ),
          );
        }

        final mid = w / 2 - (colW - 12) / 2;
        return Stack(children: [
          box('資産', 0),
          box('負債', colW + 8),
          chip('現金', Offset(mid, 70), const Offset(6, 22), 0.15, 0.4),
          chip('買掛金', Offset(mid, 70), Offset(colW + 14, 22), 0.45, 0.7),
        ]);
      });
}

class _FillDemo extends StatelessWidget {
  const _FillDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final p = _ease(_phase(t, 0.3, 0.6));
    final placed = p >= 1;
    return Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('首都は', style: TextStyle(fontSize: 13)),
          Container(
            width: 52,
            height: 24,
            alignment: Alignment.center,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: placed ? checkpointGreen : checkpointMuted, width: 2))),
            child: placed ? const _WordChip('東京', active: true) : null,
          ),
          const Text('です', style: TextStyle(fontSize: 13)),
        ]),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        // 正解の語が上の空欄へ移っていく（移り終わると語群からは消える）。
        Opacity(
          opacity: placed ? 0 : 1,
          child: Transform.translate(offset: Offset(0, -34 * p), child: _WordChip('東京', active: p > 0)),
        ),
        const SizedBox(width: 10),
        const _WordChip('大阪'),
      ]),
    ]);
  }
}

class _WordChip extends StatelessWidget {
  const _WordChip(this.text, {this.active = false});
  final String text;
  final bool active;
  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        padding: const EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(color: active ? checkpointSoftGreen : checkpointCard, borderRadius: BorderRadius.circular(10), border: Border.all(color: active ? checkpointGreen : checkpointBorder)),
        child: Text(text, textAlign: TextAlign.center, style: _small),
      );
}

class _PassageDemo extends StatelessWidget {
  const _PassageDemo(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    Widget line(double w) => Container(height: 5, width: w, margin: const EdgeInsets.only(bottom: 5), decoration: BoxDecoration(color: checkpointBorder, borderRadius: BorderRadius.circular(3)));
    Widget q(String text, double a) => Opacity(
          opacity: _phase(t, a, a + 0.15),
          child: Container(
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: checkpointSoftGreen, borderRadius: BorderRadius.circular(10)),
            child: Text(text, style: _small),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: checkpointCard, borderRadius: BorderRadius.circular(8), border: Border.all(color: checkpointBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [line(150), line(130), line(90)]),
      ),
      const SizedBox(height: 6),
      Row(children: [q('問1', 0.2), q('問2', 0.4), q('問3', 0.6)]),
    ]);
  }
}
