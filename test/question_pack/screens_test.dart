import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanisini/bridge.dart';
import 'package:nanisini/question_pack/gate_app.dart';
import 'package:nanisini/screens/question_pack_screens.dart';
import 'package:nanisini/theme/app_theme.dart';

const _v02 = 'design/question-engine/v0.2';

class _PackBridge extends NanishiniBridge {
  final added = <Map<String, Object>>[];
  final recorded = <String, Map<String, String>>{};
  String storedJson = '';

  @override
  Future<String> addQuestionPack({required String title, required String exam, required int questionCount, required String json}) async {
    added.add({'title': title, 'exam': exam, 'questionCount': questionCount, 'json': json});
    return 'pack-1';
  }

  @override
  Future<String> getQuestionPackJson(String id) async => storedJson;

  @override
  Future<Map<String, QuestionStat>> getQuestionPackStats(String id) async => {'q1': const QuestionStat(3, 2)};

  @override
  Future<void> recordQuestionPackResults(String packId, Map<String, String> outcomes) async => recorded[packId] = outcomes;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: home));
}

void main() {
  final clipboard = <String>[];
  setUp(() {
    clipboard.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      return null;
    });
  });

  testWidgets('取り込み：誤りがあれば一覧と修正依頼文のコピーを出し、登録しない', (tester) async {
    final bridge = _PackBridge();
    await _pump(tester, QuestionPackImportScreen(bridge: bridge));
    await tester.enterText(find.byType(TextField), File('$_v02/examples/broken/04-semantic-errors.json').readAsStringSync());
    await tester.pump();
    await tester.tap(find.text('検査する'));
    await tester.pumpAndSettle();
    expect(find.text('取り込めません（誤り 11件）'), findsOneWidget);
    expect(find.textContaining('[E-ANS-01]'), findsOneWidget);
    await tester.tap(find.text('AIへの修正依頼文をコピー'));
    await tester.pump();
    expect(clipboard.single, startsWith('あなたが作ったJSONを問題アプリに取り込んだところ'));
    expect(bridge.added, isEmpty);
  });

  testWidgets('取り込み：途中で切れたJSONは作り直しを案内する', (tester) async {
    await _pump(tester, QuestionPackImportScreen(bridge: _PackBridge()));
    await tester.enterText(find.byType(TextField), File('$_v02/examples/broken/02-truncated.txt').readAsStringSync());
    await tester.pump();
    await tester.tap(find.text('検査する'));
    await tester.pumpAndSettle();
    expect(find.text('JSONが途中で切れています'), findsOneWidget);
    await tester.tap(find.text('AIへの修正依頼文をコピー'));
    expect(clipboard.single, contains('問題数を半分'));
  });

  testWidgets('取り込み：包み紙つきの正しいJSONはプレビューを経て登録する', (tester) async {
    final bridge = _PackBridge();
    await _pump(tester, Builder(builder: (context) => Scaffold(body: Center(child: TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QuestionPackImportScreen(bridge: bridge))),
      child: const Text('開く'),
    )))));
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), File('$_v02/examples/broken/01-wrapped-trailing-comma.txt').readAsStringSync());
    await tester.pump();
    await tester.tap(find.text('検査する'));
    await tester.pumpAndSettle();
    expect(find.text('内容を確認'), findsOneWidget);
    expect(find.textContaining('AIが作った正解は間違っていることがあります'), findsOneWidget);
    expect(find.textContaining('1. CPUの日本語名はどれか。'), findsOneWidget);
    await tester.tap(find.text('登録する'));
    await tester.pumpAndSettle();
    expect(bridge.added.single['title'], 'テスト');
    expect(bridge.added.single['questionCount'], 1);
    final saved = jsonDecode(bridge.added.single['json'] as String) as Map;
    expect(saved['format'], 'checkpoint-question-pack');
    expect(find.text('開く'), findsOneWidget, reason: '登録後は取り込み画面も閉じて元の画面に戻る');
  });

  testWidgets('作問プロンプト：段階ごとに進み、未入力では先へ進めず、最後にコピーできる', (tester) async {
    await _pump(tester, QuestionPackPromptScreen(bridge: _PackBridge()));
    FilledButton next() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, '次へ'));
    // 1. 試験：未入力では「次へ」もパンくずの先の段階も押せない。
    expect(next().onPressed, isNull);
    expect(find.text('試験の名前を入れてください'), findsOneWidget);
    await tester.tap(find.text('コピー'));
    await tester.pump();
    expect(find.text('どの試験の、どの範囲の問題を作りますか？'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '試験'), '簿記3級');
    await tester.enterText(find.widgetWithText(TextField, '範囲'), '仕訳');
    await tester.pump();
    await tester.tap(find.text('次へ'));
    await tester.pump(const Duration(milliseconds: 500));
    // 2. 形式：動く例題つきのカード。1つ選ばれている状態から表を足す。
    expect(find.text('どの形式で出題しますか？'), findsOneWidget);
    expect(find.text('借方'), findsOneWidget, reason: '表の例題が出ている');
    await tester.tap(find.text('1つ選ぶ（単一選択）'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(next().onPressed, isNull, reason: '形式が0個なら進めない');
    await tester.tap(find.text('1つ選ぶ（単一選択）'));
    await tester.tap(find.text('表を埋める'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('次へ'));
    await tester.pump(const Duration(milliseconds: 500));
    // 3. 問題数 → 4. コピー
    expect(find.text('何問、どのくらいの難しさで作りますか？'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '問題数'), '');
    await tester.pump();
    expect(next().onPressed, isNull, reason: '問題数が空なら進めない');
    await tester.enterText(find.widgetWithText(TextField, '問題数'), '30');
    await tester.pump();
    expect(find.textContaining('10問を超えると'), findsOneWidget);
    await tester.tap(find.text('次へ'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('次へ'), findsNothing);
    await tester.tap(find.text('プロンプトをコピー'));
    await tester.pump();
    expect(clipboard.single, contains('- 試験：簿記3級'));
    expect(clipboard.single, contains('- 問題数：30問'));
    expect(clipboard.single, contains('- 使う形式：single、table'));
    expect(clipboard.single, contains('## table：'));
    expect(clipboard.single, isNot(contains('## order：')));
    // パンくずで前の段階に戻れ、入力は残っている。
    await tester.tap(find.text('試験'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.widgetWithText(TextField, '簿記3級'), findsOneWidget);
  });

  testWidgets('形式の例題アニメーション：全形式が1周しても崩れない', (tester) async {
    await _pump(tester, QuestionPackPromptScreen(bridge: _PackBridge()));
    await tester.enterText(find.widgetWithText(TextField, '試験'), 'x');
    await tester.enterText(find.widgetWithText(TextField, '範囲'), 'y');
    await tester.pump();
    await tester.tap(find.text('次へ'));
    var typed = false;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 170));
      expect(tester.takeException(), isNull, reason: '${i * 170}ms 時点で表示が崩れた');
      typed |= find.textContaining('56').evaluate().isNotEmpty;
    }
    expect(typed, isTrue, reason: '入力の例題が答えを打ち終える時点がある');
  });

  testWidgets('詳細：正解の一覧と記録を出し、練習の結果を記録する', (tester) async {
    final bridge = _PackBridge()..storedJson = File('$_v02/examples/broken/01-wrapped-trailing-comma.txt').readAsStringSync().replaceAll('\r\n', '\n').split('```json')[1].split('```')[0].replaceAll(',\n      ]', '\n      ]').replaceAll(',\n  ]', '\n  ]');
    await _pump(tester, QuestionPackDetailScreen(bridge: bridge, summary: const QuestionPackSummary(id: 'p', title: '詳細テスト', exam: 'IT', questionCount: 1, createdAt: 0)));
    await tester.pumpAndSettle();
    expect(find.textContaining('3回中 2回正解'), findsOneWidget);
    await tester.tap(find.text('解いてみる'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中央処理装置'));
    await tester.pump();
    await tester.tap(find.text('解答する'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('結果を見る'));
    await tester.pumpAndSettle();
    expect(find.text('1問中 1問正解'), findsOneWidget);
    expect(bridge.recorded['p'], {'q1': 'correct'});
  });

  testWidgets('ゲート：ready を送り、show で出題し、答え合わせ後に completed を返す', (tester) async {
    const channel = MethodChannel('nanishini/gate');
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const QuestionGateApp());
    expect(calls.single.method, 'ready');

    Future<Object?> send(String method, Object? args) async {
      Object? decoded;
      await messenger.handlePlatformMessage(channel.name, const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)), (data) {
        decoded = data == null ? null : const StandardMethodCodec().decodeEnvelope(data);
      });
      return decoded;
    }

    final bad = await send('show', {'payload': '{"questions": []}', 'purposeText': 'x', 'appLabel': 'y', 'finishLabel': 'z'});
    expect(bad, isFalse);

    final payload = jsonEncode({
      'packId': 'pack-9',
      'packTitle': '簿記',
      'passage': null,
      'choiceSets': [{'id': '勘定科目', 'choices': ['現金', '仕入']}],
      'questions': [
        {'id': 'q1', 'type': 'table', 'question': '仕訳せよ', 'explanation': '解説です', 'columns': ['借方'], 'rows': [[{'choiceSetId': '勘定科目', 'answer': '仕入'}]]},
      ],
    });
    final ok = await send('show', {'payload': payload, 'purposeText': '調べもの', 'appLabel': 'YouTube', 'finishLabel': 'YouTubeを開く'});
    expect(ok, isTrue);
    await tester.pump();
    // 新UI：見出しは「（アプリ）の前に、1問」
    expect(find.text('YouTube の前に、1問'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仕入').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('解答する'));
    await tester.pumpAndSettle();
    expect(find.text('解説です'), findsOneWidget);
    await tester.tap(find.text('YouTubeを開く'));
    await tester.pump();
    // 答え合わせの後に「このあとは？」（D-018・D-040）。選ぶまで completed は返さない
    expect(calls.where((c) => c.method == 'completed'), isEmpty);
    expect(find.text('このあとは？'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gate_use')));
    await tester.pump();
    final completed = calls.last;
    expect(completed.method, 'completed');
    expect(completed.arguments, {'packId': 'pack-9', 'outcomes': {'q1': 'correct'}, 'action': 'use'});
  });
}
