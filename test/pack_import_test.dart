import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/question_engine/question_engine.dart';
import 'package:nanisini/question_engine/repository.dart';
import 'package:nanisini/question_player/pack_import_screen.dart';
import 'package:nanisini/theme/app_theme.dart';

void main() {
  final source = File('examples/all-image-examples-plus-self.cpq.json').readAsStringSync();
  String withRevision(int revision, {String? packId, String? title}) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    data['revision'] = revision;
    if (packId != null) data['packId'] = packId;
    if (title != null) data['title'] = title;
    return jsonEncode(data);
  }

  late Directory dir;
  late QuestionPackRepository repo;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('cpq_import_');
    repo = QuestionPackRepository(dir);
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('PackCandidate', () {
    test('reads a valid pack and strips a BOM', () {
      final c = PackCandidate.read('﻿$source');
      expect(c.ok, isTrue);
      expect(c.pack!.questions, hasLength(10));
    });

    test('reports schema problems with their location', () {
      final data = jsonDecode(source) as Map<String, dynamic>;
      data.remove('authorName');
      final c = PackCandidate.read(jsonEncode(data));
      expect(c.ok, isFalse);
      expect(c.issues, isNotEmpty);
    });

    test('rejects broken JSON and non UTF-8 bytes', () {
      expect(PackCandidate.read('{ "formatVersion": ').ok, isFalse);
      final bad = PackCandidate.bytes([0xff, 0xfe, 0x00]);
      expect(bad.ok, isFalse);
      expect(bad.message, contains('UTF-8'));
    });

    test('status: only a newer revision replaces', () {
      final v1 = PackCandidate.read(withRevision(1)).pack!;
      final v2 = PackCandidate.read(withRevision(2)).pack!;
      expect(packStatus(v1, null), PackStatus.fresh);
      expect(packStatus(v2, v1), PackStatus.newer);
      expect(packStatus(v1, v1), PackStatus.notNewer);
    });
  });

  group('repository list and delete', () {
    test('lists saved packs by title and deletes one', () async {
      await repo.save(PackCandidate.read(withRevision(1, packId: 'b-pack', title: 'い')).pack!);
      await repo.save(PackCandidate.read(withRevision(1, packId: 'a-pack', title: 'あ')).pack!);
      File('${dir.path}${Platform.pathSeparator}broken.cpq.json').writeAsStringSync('{');
      final listed = await repo.list();
      expect(listed.packs.map((p) => p.title), ['あ', 'い']);
      expect(listed.unreadable, 1);
      expect(await repo.delete('a-pack'), isTrue);
      expect(await repo.delete('a-pack'), isFalse);
      expect((await repo.list()).packs.map((p) => p.packId), ['b-pack']);
    });
  });

  group('import screen', () {
    Future<void> open(WidgetTester tester, {Future<PickedPackFile?> Function(int)? pick, List<String?>? popped}) async {
      tester.view.physicalSize = const Size(420, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  final r = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => PackImportScreen(
                        repository: () async => repo,
                        pickFile: pick ?? (_) async => null,
                      ),
                    ),
                  );
                  popped?.add(r);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    /// ファイルの読み書きは実時間で進める。
    /// 重い時でも間に合うよう、実時間と画面の更新を交互に何度か進める。
    Future<void> io(WidgetTester tester, Future<void> Function() action) async {
      await tester.runAsync(action);
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('paste, preview, confirm, then save', (tester) async {
      final popped = <String?>[];
      await open(tester, popped: popped);
      await tester.enterText(find.byKey(const ValueKey('import_paste')), source);
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_check_paste'))));
      expect(find.text('6方式すべての動作確認（架空の例題）'), findsOneWidget);
      expect(find.text('CC0-1.0'), findsOneWidget);
      final save = find.byKey(const ValueKey('import_save'));
      expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: '確認するまで保存しない');

      await tester.tap(find.byKey(const ValueKey('import_confirm')));
      await tester.pump();
      await io(tester, () => tester.tap(save));
      expect(popped, ['checkpoint-demo-six-modes']);
      final stored = await tester.runAsync(() => repo.load('checkpoint-demo-six-modes'));
      expect(stored?.questions, hasLength(10));
    });

    testWidgets('same revision is refused without a save button', (tester) async {
      await tester.runAsync(() => repo.save(PackCandidate.read(source).pack!));
      await open(tester);
      await tester.enterText(find.byKey(const ValueKey('import_paste')), source);
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_check_paste'))));
      expect(find.byKey(const ValueKey('import_duplicate')), findsOneWidget);
      expect(find.byKey(const ValueKey('import_save')), findsNothing);
    });

    testWidgets('newer revision replaces the stored pack', (tester) async {
      await tester.runAsync(() => repo.save(PackCandidate.read(source).pack!));
      await open(tester);
      await tester.enterText(find.byKey(const ValueKey('import_paste')), withRevision(2));
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_check_paste'))));
      expect(find.byKey(const ValueKey('import_replace')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('import_confirm')));
      await tester.pump();
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_save'))));
      final stored = await tester.runAsync(() => repo.load('checkpoint-demo-six-modes'));
      expect(stored?.revision, 2);
    });

    testWidgets('invalid pack lists problems and saves nothing', (tester) async {
      await open(tester);
      final data = jsonDecode(source) as Map<String, dynamic>;
      (data['questions'] as List).first['answerKey'] = {'optionId': 'zzz'};
      await tester.enterText(find.byKey(const ValueKey('import_paste')), jsonEncode(data));
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_check_paste'))));
      expect(find.byKey(const ValueKey('import_failed')), findsOneWidget);
      expect((await tester.runAsync(() => repo.list()))!.packs, isEmpty);
    });

    testWidgets('picked file goes to preview; cancel and too-large stay', (tester) async {
      var next = 0;
      await open(
        tester,
        pick: (max) async {
          expect(max, const QuestionPackCodec().maxBytes);
          next++;
          if (next == 1) return null;
          if (next == 2) throw PlatformException(code: 'too_large');
          return PickedPackFile(name: 'sample.cpq.json', bytes: Uint8List.fromList(utf8.encode(source)));
        },
      );
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_pick'))));
      expect(find.byKey(const ValueKey('import_title')), findsNothing);
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_pick'))));
      expect(find.byKey(const ValueKey('import_error')), findsOneWidget);
      await io(tester, () => tester.tap(find.byKey(const ValueKey('import_pick'))));
      expect(find.byKey(const ValueKey('import_title')), findsOneWidget);
      expect(find.textContaining('sample.cpq.json'), findsOneWidget);
    });
  });
}
