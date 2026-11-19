import 'package:flutter/material.dart';

import '../bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import 'home_screen.dart';
import 'journey_record_screen.dart';
import 'bookshelf_screen.dart';
import 'settings_screen.dart';

/// 下部タブ：ホーム／本棚／記録／設定 の固定4つ（UI設計 v0.2 D-020、v0.3 D-050 で問題集→本棚）。
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.bridge, required this.snapshot, required this.onRefresh});
  final NanishiniBridge bridge;
  final AppSnapshot snapshot;
  final Future<void> Function() onRefresh;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;
  // 本棚タブは自分で状態を読み込むため、タブを開くたびに作り直して最新にする。
  int booksGeneration = 0;

  void select(int v) => setState(() {
    if (v == 1 && index != 1) booksGeneration++;
    index = v;
  });

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final screens = [
      HomeScreen(
        bridge: widget.bridge,
        snapshot: widget.snapshot,
        onRefresh: widget.onRefresh,
        onOpenSettings: () => select(3),
        onOpenBooks: () => select(1),
      ),
      BookshelfScreen(key: ValueKey(booksGeneration), bridge: widget.bridge),
      JourneyRecordScreen(bridge: widget.bridge, snapshot: widget.snapshot, onRefresh: widget.onRefresh),
      SettingsScreen(bridge: widget.bridge, snapshot: widget.snapshot, onRefresh: widget.onRefresh),
    ];
    return Scaffold(
      body: IndexedStack(index: index, children: screens),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.hair))),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (v) {
            // 本棚タブで変えた内容（使用中・問題の追加）をホームと記録に反映する。
            if (index == 1 && v != 1) widget.onRefresh();
            select(v);
          },
          destinations: const [
            NavigationDestination(icon: JourneyTabIcon(JourneyIcon.home), label: 'ホーム'),
            NavigationDestination(icon: JourneyTabIcon(JourneyIcon.book), label: '本棚'),
            NavigationDestination(icon: JourneyTabIcon(JourneyIcon.record), label: '記録'),
            NavigationDestination(icon: JourneyTabIcon(JourneyIcon.settings), label: '設定'),
          ],
        ),
      ),
    );
  }
}
