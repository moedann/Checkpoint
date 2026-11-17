import 'package:flutter/material.dart';

import '../bridge.dart';
import '../question_engine/question_engine.dart';
import '../question_engine/repository.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'pack_import_screen.dart' show openPackRepository;
import 'pack_practice_screen.dart' show countsAsUnderstood;
import 'question_player.dart';

/// 開く前の1問を全画面で解くアプリ（GateActivity の Flutter 側、D-049）。
class GateApp extends StatelessWidget {
  const GateApp({super.key, this.bridge = const MethodChannelNanishiniBridge(), this.repository});
  final NanishiniBridge bridge;

  /// テスト用。なければアプリ専用のフォルダを開く。
  final Future<QuestionPackRepository> Function()? repository;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'チェックポイント',
    theme: buildAppTheme(),
    darkTheme: buildAppTheme(brightness: Brightness.dark),
    themeMode: ThemeMode.system,
    locale: appLocale,
    supportedLocales: const [appLocale],
    localizationsDelegates: appLocalizationsDelegates,
    home: GateScreen(bridge: bridge, repository: repository ?? () => openPackRepository(bridge)),
  );
}

enum _GatePhase { loading, asking, choosing }

/// 1問 → 答え合わせ → このあとは？（勉強を続ける／（アプリ）を使う／今は開かない）。
/// Kotlin のオーバーレイの1問（D-018・D-040）と同じ選択肢。読み込めない時は止めずに［使う］で返す。
class GateScreen extends StatefulWidget {
  const GateScreen({super.key, required this.bridge, required this.repository});
  final NanishiniBridge bridge;
  final Future<QuestionPackRepository> Function() repository;

  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  _GatePhase phase = _GatePhase.loading;
  GateRequest? request;
  Question? question;
  bool finishing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await widget.bridge.getGateRequest();
      final ids = r == null ? null : parsePackQuestionId(r.questionId);
      if (r == null || ids == null) return _finish('use');
      final pack = await (await widget.repository()).load(ids.$1);
      final q = pack?.questions.where((x) => x.id == ids.$2).firstOrNull;
      if (q == null) return _finish('use');
      if (!mounted) return;
      setState(() {
        request = r;
        question = q;
        phase = _GatePhase.asking;
      });
    } catch (_) {
      await _finish('use');
    }
  }

  Future<void> _finish(String action) async {
    if (finishing) return;
    finishing = true;
    try {
      await widget.bridge.finishGate(action);
    } catch (_) {
      finishing = false;
    }
  }

  Future<void> _reviewed(QuestionAnswer a, GradeResult r) async {
    setState(() => phase = _GatePhase.choosing);
    try {
      await widget.bridge.recordReviewAnswer(request!.questionId, countsAsUnderstood(a, r));
    } catch (_) {
      // 記録できなくても先へ進める
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final r = request;
    return Scaffold(
      body: SafeArea(
        child: switch (phase) {
          _GatePhase.loading => const Center(child: CircularProgressIndicator()),
          _GatePhase.asking => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                child: Row(
                  children: [
                    const PeakMark(width: 36),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${r!.appLabel} の前に、1問', style: Theme.of(context).textTheme.titleMedium)),
                    TextButton(
                      key: const ValueKey('gate_skip'),
                      style: TextButton.styleFrom(foregroundColor: c.muted),
                      onPressed: () => _finish('skip'),
                      child: const Text('今は開かない'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: QuestionPlayer(question: question!, reviewLabel: 'このあとを選ぶ', onReviewed: _reviewed),
              ),
            ],
          ),
          _GatePhase.choosing => Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                const Center(child: PeakMark(width: 96)),
                const SizedBox(height: 16),
                Text('このあとは？', textAlign: TextAlign.center, style: headline(26, color: c.ink)),
                const Spacer(),
                FilledButton(key: const ValueKey('gate_study'), onPressed: () => _finish('study'), child: const Text('勉強を続ける')),
                const SizedBox(height: 8),
                OutlinedButton(key: const ValueKey('gate_use'), onPressed: () => _finish('use'), child: Text('${r!.appLabel}を使う')),
                TextButton(
                  key: const ValueKey('gate_skip_after'),
                  style: TextButton.styleFrom(foregroundColor: c.muted),
                  onPressed: () => _finish('skip'),
                  child: const Text('今は開かない'),
                ),
                const Caption('［勉強を続ける］［今は開かない］はホーム画面に戻ります。', align: TextAlign.center),
              ],
            ),
          ),
        },
      ),
    );
  }
}
