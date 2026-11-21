import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/screens/management_screens.dart';
import 'package:nanisini/theme/app_theme.dart';

import 'widget_test.dart' show FakeBridge;

class _Bridge extends FakeBridge {
  _Bridge(AppSnapshot s) : super(snapshot: s);
  final orders = <List<String>>[];
  final added = <String>[];
  final deleted = <String>[];
  @override
  Future<void> setActivityOrder(List<String> ids) async {
    orders.add(ids);
    final byId = {for (final a in snapshot.activityCategories) a.id: a};
    snapshot = _with(snapshot, [for (final (i, id) in ids.indexed) byId[id]!.copyWith(displayOrder: i)]);
  }

  @override
  Future<void> addActivityCategory(ActivityCategoryDraft draft) async {
    added.add(draft.name);
    snapshot = _with(snapshot, [...snapshot.activityCategories, ActivityCategory(id: 'n${added.length}', name: draft.name, displayOrder: 99, isDefault: false)]);
  }

  @override
  Future<void> deleteActivityCategory(String id) async {
    deleted.add(id);
    snapshot = _with(snapshot, snapshot.activityCategories.where((a) => a.id != id).toList());
  }
}

AppSnapshot _with(AppSnapshot s, List<ActivityCategory> a) => AppSnapshot(
      introAccepted: true,
      permissionSummary: s.permissionSummary,
      pauseSummary: s.pauseSummary,
      purposeCategories: const [],
      purposeItems: const [],
      activityCategories: a,
      privacyConfiguration: s.privacyConfiguration,
    );

void main() {
  final base = AppSnapshot(
    introAccepted: true,
    permissionSummary: const PermissionSummary(accessibilityEnabled: true, overlayEnabled: true, serviceRunning: true, lastDetectedApp: '', exclusionStatus: ''),
    pauseSummary: const FeaturePauseSummary(description: ''),
    purposeCategories: const [],
    purposeItems: const [],
    activityCategories: const [
      ActivityCategory(id: 'study', name: '問題を解く', displayOrder: 0, isDefault: true),
      ActivityCategory(id: 'desk', name: '机に向かう', displayOrder: 1, isDefault: false),
      ActivityCategory(id: 'walk', name: '散歩', displayOrder: 2, isDefault: false),
    ],
    privacyConfiguration: const PrivacyConfiguration(summary: ''),
  );

  testWidgets('候補を並べ替え・追加・削除をその場で行う（D-056）', (tester) async {
    final bridge = _Bridge(base);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: ActivityManagementScreen(bridge: bridge)));
    await tester.pumpAndSettle();
    expect(find.text('この順で出ます'), findsOneWidget);
    // 初期の候補は消せない
    expect(find.byKey(const ValueKey('delete_study')), findsNothing);

    // 散歩を一番上へ
    final handle = find.byIcon(Icons.drag_indicator_rounded).at(2);
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    expect(bridge.orders.last, ['walk', 'study', 'desk']);

    await tester.enterText(find.byKey(const ValueKey('candidate_input')), '英単語を10個');
    await tester.tap(find.byKey(const ValueKey('candidate_add')));
    await tester.pumpAndSettle();
    expect(bridge.added, ['英単語を10個']);
    expect(find.text('英単語を10個'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('delete_desk')));
    await tester.pumpAndSettle();
    expect(bridge.deleted, ['desk']);
    expect(find.text('机に向かう'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('空の名前は足さない', (tester) async {
    final bridge = _Bridge(base);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: ActivityManagementScreen(bridge: bridge)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('candidate_add')));
    await tester.pumpAndSettle();
    expect(bridge.added, isEmpty);
    expect(find.text('ジャンル名を入力してください'), findsOneWidget);
  });
}
