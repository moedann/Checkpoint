import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// UI設計 v0.2「旅」の色（design/ui/v0.2/UI_DESIGN.md §3.1）。
///
/// 画面からは `JourneyColors.of(context)` で参照する。昼／夜は端末のダーク設定に追従する。
@immutable
class JourneyColors extends ThemeExtension<JourneyColors> {
  const JourneyColors({
    required this.paper,
    required this.card,
    required this.sand,
    required this.ink,
    required this.muted,
    required this.verm,
    required this.onVerm,
    required this.teal,
    required this.teal2,
    required this.moss,
    required this.moss2,
    required this.line,
    required this.hair,
    required this.m1,
    required this.m1b,
    required this.m2,
    required this.m3,
    required this.m4,
    required this.dot,
    required this.shade,
    required this.lite,
    required this.cast,
  });

  final Color paper, card, sand, ink, muted, verm, onVerm;
  final Color teal, teal2, moss, moss2, line, hair;
  // 山の層（絵だけに使う）
  final Color m1, m1b, m2, m3, m4, dot, shade, lite, cast;

  static const light = JourneyColors(
    paper: Color(0xFFF4ECDC),
    card: Color(0xFFFBF6EA),
    sand: Color(0xFFE9DCC3),
    ink: Color(0xFF1F2A2C),
    muted: Color(0xFF62584A),
    verm: Color(0xFFB23A12),
    onVerm: Color(0xFFFFF8EC),
    teal: Color(0xFF2B5B60),
    teal2: Color(0xFF1E474C),
    moss: Color(0xFF4A6A3A),
    moss2: Color(0xFF3C5930),
    line: Color(0xFF8F7F62),
    hair: Color(0xFFCDBFA2),
    m1: Color(0xFFD9C8A6),
    m1b: Color(0xFFC9B58F),
    m2: Color(0xFFE3D4B6),
    m3: Color(0xFFECDFC6),
    m4: Color(0xFFF6EEDD),
    dot: Color(0xFFFFFDF6),
    shade: Color(0x2950320F),
    lite: Color(0x80FFFCF0),
    cast: Color(0x6B462D0F),
  );

  static const dark = JourneyColors(
    paper: Color(0xFF131C1C),
    card: Color(0xFF1C2827),
    sand: Color(0xFF243231),
    ink: Color(0xFFEFE6D4),
    muted: Color(0xFFB5A994),
    verm: Color(0xFFF2936B),
    onVerm: Color(0xFF131C1C),
    teal: Color(0xFF0C1414),
    teal2: Color(0xFF060B0B),
    moss: Color(0xFF6F9160),
    moss2: Color(0xFF55764A),
    line: Color(0xFF5B6B66),
    hair: Color(0xFF34443F),
    m1: Color(0xFF22312F),
    m1b: Color(0xFF172221),
    m2: Color(0xFF1D2B2A),
    m3: Color(0xFF182423),
    m4: Color(0xFF131C1C),
    dot: Color(0xFF131C1C),
    shade: Color(0x47000000),
    lite: Color(0x0FFFF5E1),
    cast: Color(0x99000000),
  );

  static JourneyColors of(BuildContext context) =>
      Theme.of(context).extension<JourneyColors>() ?? light;

  @override
  JourneyColors copyWith() => this;

  @override
  JourneyColors lerp(ThemeExtension<JourneyColors>? other, double t) =>
      t < .5 || other is! JourneyColors ? this : other;
}

/// 見出し・問題文・強調する数字の書体（§3.2）。
///
/// どの端末でも同じに見えるよう、同梱済みの Zen Kaku Gothic New の太字に統一する
/// （端末の明朝は機種によって違う・無いため。2026-11-15 ユーザー指示「フォントを統一」）。
TextStyle headline(double size, {Color? color, double height = 1.3}) => TextStyle(
  fontFamily: 'ZenKakuGothicNew',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: height,
  color: color,
);

const journeyRadius = 14.0;

// 既存画面が使う名前を残す互換用の別名（昼の値）。新しい画面は JourneyColors を使う。
const checkpointGreen = Color(0xFFB23A12);
const checkpointInk = Color(0xFF1F2A2C);
const checkpointMuted = Color(0xFF62584A);
const checkpointBorder = Color(0xFFCDBFA2);
const checkpointSoftGreen = Color(0xFFE9DCC3);
const checkpointOrange = Color(0xFF2B5B60); // 注意の色（新UIの teal）
const checkpointCard = Color(0xFFFBF6EA);
const checkpointOk = Color(0xFF4A6A3A);
const checkpointNg = Color(0xFFB23A12);
const checkpointTeal = Color(0xFF2B5B60);

ThemeData buildAppTheme({Brightness brightness = Brightness.light}) {
  final c = brightness == Brightness.dark ? JourneyColors.dark : JourneyColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.verm,
    onPrimary: c.onVerm,
    secondary: c.moss,
    onSecondary: c.dot,
    error: c.verm,
    onError: c.onVerm,
    surface: c.paper,
    onSurface: c.ink,
    onSurfaceVariant: c.muted,
    surfaceContainerLowest: c.card,
    surfaceContainerLow: c.card,
    surfaceContainer: c.card,
    surfaceContainerHigh: c.card,
    surfaceContainerHighest: c.sand,
    outline: c.line,
    outlineVariant: c.hair,
    primaryContainer: c.sand,
    onPrimaryContainer: c.ink,
    secondaryContainer: c.sand,
    onSecondaryContainer: c.ink,
  );
  final radius = BorderRadius.circular(journeyRadius);
  final title = headline(22, color: c.ink, height: 1.35);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'ZenKakuGothicNew',
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.paper,
    canvasColor: c.paper,
    appBarTheme: AppBarTheme(
      backgroundColor: c.paper,
      foregroundColor: c.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: title,
    ),
    textTheme: TextTheme(
      headlineMedium: headline(30, color: c.ink),
      headlineSmall: headline(26, color: c.ink),
      titleLarge: title,
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, color: c.ink),
      bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: c.ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.5, color: c.ink),
      bodySmall: TextStyle(fontSize: 13, height: 1.4, color: c.muted),
      labelLarge: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: c.paper,
      indicatorColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? c.verm : c.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? c.verm : c.muted),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.verm,
        foregroundColor: c.onVerm,
        minimumSize: const Size(48, 56),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: c.card,
        foregroundColor: c.ink,
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: c.line, width: 1.5),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.verm,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.verm,
      foregroundColor: c.onVerm,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.card,
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.line)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.line)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.verm, width: 2)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onVerm : c.line),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.verm : c.card),
      trackOutlineColor: WidgetStatePropertyAll(c.line),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.verm : Colors.transparent),
      checkColor: WidgetStatePropertyAll(c.onVerm),
      side: BorderSide(color: c.line, width: 1.5),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.verm : c.line),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.sand,
      side: BorderSide.none,
      labelStyle: TextStyle(fontSize: 13, color: c.ink),
      shape: const StadiumBorder(),
    ),
    listTileTheme: ListTileThemeData(iconColor: c.muted, textColor: c.ink),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.verm, linearTrackColor: c.hair),
    snackBarTheme: SnackBarThemeData(backgroundColor: c.ink, contentTextStyle: TextStyle(color: c.paper)),
    dialogTheme: DialogThemeData(
      backgroundColor: c.paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.paper,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.line,
    ),
    popupMenuTheme: PopupMenuThemeData(color: c.card, surfaceTintColor: Colors.transparent),
    dividerTheme: DividerThemeData(color: c.hair, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: c.card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: c.hair)),
    ),
  );
}

/// アプリは日本語だけ。カレンダー・時刻選択・コピーのメニューなど標準の部品も日本語にする。
const appLocale = Locale('ja', 'JP');
const appLocalizationsDelegates = <LocalizationsDelegate<Object>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];
