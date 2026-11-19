import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/screens/journey_record_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

import 'home_screen_test.dart' as hs;
import 'widget_test.dart' as wt;

/// 実機確認（2026-11-17）で見つかった表示の不具合の再発防止。
void main() {
  testWidgets('record week bars do not overflow with large system text', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625; // Pixel 7a
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final now = DateTime(2026, 11, 17, 19);
    final snap = hs.snapshot(log: [StudyAnswer(now.millisecondsSinceEpoch, 'q1', false)]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: JourneyRecordScreen(bridge: wt.FakeBridge(snapshot: snap), snapshot: snap, onRefresh: () async {}, now: () => now),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // v0.3（D-053）：週の棒は2枚目のカード
    await tester.drag(find.byKey(const ValueKey('record_pages')), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('火'), findsOneWidget);
  });

  testWidgets('date picker is shown in Japanese', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        locale: appLocale,
        supportedLocales: const [appLocale],
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDatePicker(context: context, firstDate: DateTime(2026), lastDate: DateTime(2027), initialDate: DateTime(2026, 11, 17)),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('キャンセル'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });
}
