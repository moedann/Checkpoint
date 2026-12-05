import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'grading.dart';
import 'model.dart';
import 'player.dart';

/// ゲート（対象アプリを開く前のオーバーレイ）で新形式の問題を出すアプリ。
/// Kotlin の FlutterQuestionGate が専用のFlutterEngineで起動する（main.dart の questionGateMain）。
///
/// チャネル nanishini/gate
///   Dart → Kotlin: ready / completed {packId, outcomes, action} / failed {message}
///   action はこのあとの選択：use（使う）／study（勉強を続ける）／skip（今は開かない）（D-018・D-040）
///   Kotlin → Dart: show {payload, purposeText, appLabel, finishLabel} → true（表示できた）/ false
class QuestionGateApp extends StatefulWidget {
  const QuestionGateApp({super.key, this.channel = const MethodChannel('nanishini/gate')});
  final MethodChannel channel;
  @override
  State<QuestionGateApp> createState() => _QuestionGateAppState();
}

class GateRequest {
  const GateRequest({required this.packId, required this.packTitle, required this.unit, required this.purposeText, required this.appLabel, required this.finishLabel});
  final String packId;
  final String packTitle;
  final QuestionUnit unit;
  final String purposeText;
  final String appLabel;
  final String finishLabel;

  /// Kotlin から受け取った引数を解釈する。壊れていれば [QuestionFormatException]。
  factory GateRequest.fromArgs(Map<dynamic, dynamic> args) {
    final payload = args['payload'];
    if (payload is! String) throw QuestionFormatException('payload がありません');
    final map = (jsonDecode(payload) as Map).cast<String, dynamic>();
    final choiceSets = parseChoiceSets(map['choiceSets']);
    final questions = [for (final q in (map['questions'] as List? ?? const [])) parseQuestion((q as Map).cast<String, dynamic>(), choiceSets)];
    if (questions.isEmpty) throw QuestionFormatException('問題がありません');
    return GateRequest(
      packId: map['packId'] as String? ?? '',
      packTitle: map['packTitle'] as String? ?? '',
      unit: QuestionUnit(questions: questions, passage: map['passage'] as String?),
      purposeText: args['purposeText'] as String? ?? '',
      appLabel: args['appLabel'] as String? ?? '',
      finishLabel: args['finishLabel'] as String? ?? '開く',
    );
  }
}

class _QuestionGateAppState extends State<QuestionGateApp> {
  GateRequest? _request;
  /// 答え合わせが終わり、このあとを選んでいるところ。
  List<AnsweredQuestion>? _answered;
  String? _errorSummary;
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.channel.setMethodCallHandler(_onCall);
    // 描画中のエラー（はみ出しの警告など実害のないものを含む）で即座に失敗にはしない。
    // 画面が止まっても抜けられるよう、「このまま進む」を出してユーザーが選べるようにする。
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      final summary = details.exceptionAsString().split('\n').first;
      if (_errorSummary != null || _request == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _request != null) setState(() => _errorSummary = summary);
      });
    };
    widget.channel.invokeMethod('ready');
  }

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method != 'show') throw MissingPluginException();
    try {
      final request = GateRequest.fromArgs(call.arguments as Map);
      setState(() {
        _request = request;
        _answered = null;
        _errorSummary = null;
        _generation++;
      });
      return true;
    } catch (e) {
      debugPrint('gate show failed: $e');
      return false;
    }
  }

  void _fail(String message) {
    if (_request == null) return;
    setState(() {
      _request = null;
      _errorSummary = null;
    });
    widget.channel.invokeMethod('failed', {'message': message});
  }

  void _choose(GateRequest request, List<AnsweredQuestion> answered, String action) {
    setState(() {
      _request = null;
      _answered = null;
    });
    widget.channel.invokeMethod('completed', {
      'packId': request.packId,
      'outcomes': {for (final a in answered) a.question.id: a.result.outcome.wire},
      'action': action,
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = _request;
    final answered = _answered;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(brightness: Brightness.dark),
      themeMode: ThemeMode.system,
      locale: appLocale,
      supportedLocales: const [appLocale],
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(
        bottomNavigationBar: r == null || _errorSummary == null
            ? null
            : SafeArea(
                child: Container(
                  color: checkpointSoftGreen,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(children: [
                    const Expanded(child: Text('問題の表示に不具合が起きました', style: TextStyle(fontSize: 13))),
                    TextButton(onPressed: () => _fail('表示エラー：$_errorSummary'), child: const Text('このまま進む')),
                  ]),
                ),
              ),
        body: SafeArea(
          child: r == null
              ? const Center(child: CircularProgressIndicator())
              : answered != null
                  ? _GateChoices(appLabel: r.appLabel, onChoose: (action) => _choose(r, answered, action))
                  : UnitPlayer(
                      key: ValueKey(_generation),
                      unit: r.unit,
                      finishLabel: r.finishLabel,
                      header: _GateHeader(r),
                      onFinished: (a) => setState(() => _answered = a),
                    ),
        ),
      ),
    );
  }
}

class _GateHeader extends StatelessWidget {
  const _GateHeader(this.r);
  final GateRequest r;
  @override
  Widget build(BuildContext context) => Row(children: [
        const PeakMark(width: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.appLabel.isEmpty ? 'アプリ' : r.appLabel} の前に、1問', style: Theme.of(context).textTheme.titleMedium),
            if (r.packTitle.isNotEmpty) Caption(r.packTitle),
          ]),
        ),
      ]);
}

/// 答え合わせの後の選択（Kotlin のオーバーレイの1問と同じ、D-018・D-040）。
class _GateChoices extends StatelessWidget {
  const _GateChoices({required this.appLabel, required this.onChoose});
  final String appLabel;
  final void Function(String action) onChoose;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final app = appLabel.isEmpty ? 'アプリ' : appLabel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Spacer(),
        const Center(child: PeakMark(width: 96)),
        const SizedBox(height: 16),
        Text('このあとは？', textAlign: TextAlign.center, style: headline(26, color: c.ink)),
        const Spacer(),
        FilledButton(key: const ValueKey('gate_study'), onPressed: () => onChoose('study'), child: const Text('勉強を続ける')),
        const SizedBox(height: 8),
        OutlinedButton(key: const ValueKey('gate_use'), onPressed: () => onChoose('use'), child: Text('$appを使う')),
        TextButton(
          key: const ValueKey('gate_skip'),
          style: TextButton.styleFrom(foregroundColor: c.muted),
          onPressed: () => onChoose('skip'),
          child: const Text('今は開かない'),
        ),
        const Caption('［勉強を続ける］［今は開かない］はホーム画面に戻ります。', align: TextAlign.center),
      ]),
    );
  }
}
