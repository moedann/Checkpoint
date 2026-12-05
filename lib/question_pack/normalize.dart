import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// 採点・重複判定用の正規化。
/// Unicode NFKC、前後の空白除去、連続空白を1つに、英字を小文字に。
/// 規則の正本は design/question-engine/v0.2/formats/FORMAT_GUIDE.md。
String normalizeAnswer(String value) {
  final nfkc = unorm.nfkc(value);
  return nfkc.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// 数値の入力を解析する。全角数字・桁区切りカンマ・全角マイナス等を受け付ける。
/// 数値として読めなければ null。
double? parseNumberInput(String value) {
  var s = unorm.nfkc(value).trim();
  s = s.replaceAll(RegExp(r'[−‒–—―﹣]'), '-');
  s = s.replaceAll(RegExp(r'[,\s]'), '');
  if (s.startsWith('+')) s = s.substring(1);
  if (!RegExp(r'^-?(\d+\.?\d*|\.\d+)$').hasMatch(s)) return null;
  return double.tryParse(s);
}

/// 許容誤差つきの数値比較。浮動小数点の誤差を吸収する。
bool numberMatches(double input, num expected, num tolerance) {
  final diff = (input - expected).abs();
  final epsilon = 1e-9 * (expected.abs() > 1 ? expected.abs() : 1);
  return diff <= tolerance + epsilon;
}

/// 数値を表示用の文字列にする（整数なら小数点なし、3桁区切り）。
String formatNumber(num value) {
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    final s = value.round().abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return '${value < 0 ? '-' : ''}$buf';
  }
  return value.toString();
}
