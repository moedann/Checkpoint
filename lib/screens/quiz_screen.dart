import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import 'dart:convert';

import '../question_pack/grading.dart';
import '../question_pack/model.dart';
import '../question_pack/player.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'review_questions_screen.dart' show StructuredQuestion;

enum _Phase { asking, result, milestone }

/// ホームの［出発する］から解く1問（C-1・C-2 の枠をアプリ内に置いたもの）と節目（B-3）。
///
/// 開く前のオーバーレイ（Kotlin）とは別の画面。道の進み方はどこで解いても同じ（§2）。
class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.bridge, required this.initial, this.first, this.onlyRetry = false, this.bookId});
  final NanishiniBridge bridge;
  final AppSnapshot initial;
  final ReviewQuestion? first;

  /// この本の問題だけを出す（本棚の［この本で解く］、D-051）。使う／休ませるに関係なく出す。
  final String? bookId;

  /// もう一度解きたい問題（直近が不正解）だけを出す。
  final bool onlyRetry;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late AppSnapshot s = widget.initial;
  late ReviewQuestion? q = widget.first ?? _pick(null);
  _Phase phase = _Phase.asking;
  int? choice;
  final input = TextEditingController();
  bool correct = false;
  bool saving = false;
  BookProgress? reached;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  ReviewQuestion? _pick(String? previousId) {
    if (!widget.onlyRetry) return pickNextQuestion(s, previousId: previousId, bookId: widget.bookId);
    final retry = s.journeyQuestions
        .where((x) => x.isEnabled && x.lastCorrect == false && x.id != previousId && (widget.bookId == null || x.bookId == widget.bookId))
        .toList()
      ..shuffle();
    return retry.firstOrNull;
  }

  StructuredQuestion get structured => StructuredQuestion.from(q!.question, q!.answer);
  bool get hasChoices => structured.a.isNotEmpty;

  Future<void> answer() async {
    final question = q!;
    final given = hasChoices ? [structured.a, structured.b, structured.c][choice!] : input.text;
    await _record(question, isAnswerCorrect(given, question.answer));
    if (mounted) setState(() => phase = _Phase.result);
  }

  /// AI で作った問題集の問題（JSON v2、D-048）。答え合わせはプレイヤーが出すので、記録したら次へ（節目なら節目）。
  /// 本文を共有する問題はまとめて出し、全問の結果を記録する。道に数えるのは選んだ問題が正解だったか。
  Future<void> _packReviewed(ReviewQuestion question, List<AnsweredQuestion> answered) async {
    final ids = parsePackQuestionId(question.id);
    if (ids != null) {
      try {
        await widget.bridge.recordQuestionPackResults(ids.$1, {for (final a in answered) a.question.id: a.result.outcome.wire});
      } catch (_) {
        // 記録できなくても先へ進める
      }
    }
    final mine = answered.where((a) => a.question.id == ids?.$2).firstOrNull;
    await _record(question, mine?.result.outcome.wire == 'correct', alreadyRecorded: true);
    if (!mounted) return;
    if (reached != null) {
      setState(() => phase = _Phase.milestone);
    } else {
      nextQuestion();
    }
  }

  final _packUnits = <String, Future<QuestionUnit?>>{};
  Future<QuestionUnit?> _packUnit(ReviewQuestion question) => _packUnits.putIfAbsent(question.id, () async {
    final ids = parsePackQuestionId(question.id);
    if (ids == null) return null;
    final pack = QuestionPack.fromJson((jsonDecode(await widget.bridge.getQuestionPackJson(ids.$1)) as Map).cast<String, dynamic>());
    return pack.units.where((u) => u.questions.any((q) => q.id == ids.$2)).firstOrNull;
  });

  Future<void> _record(ReviewQuestion question, bool ok, {bool alreadyRecorded = false}) async {
    final before = JourneyProgress.from(s).bookOf(question.bookId);
    setState(() => saving = true);
    try {
      if (!alreadyRecorded) await widget.bridge.recordReviewAnswer(question.id, ok);
      s = await widget.bridge.loadSnapshot();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('回答を記録できませんでした')));
      }
    }
    final after = JourneyProgress.from(s).bookOf(question.bookId);
    if (!mounted) return;
    setState(() {
      saving = false;
      correct = ok;
      reached = before != null && after != null && after.understood ~/ questionsPerStage > before.understood ~/ questionsPerStage
          ? after
          : null;
    });
  }

  void nextQuestion() {
    if (reached != null && phase == _Phase.result) {
      setState(() => phase = _Phase.milestone);
      return;
    }
    final n = _pick(q?.id);
    if (n == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      q = n;
      phase = _Phase.asking;
      choice = null;
      input.clear();
      reached = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final question = q;
    if (question == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(widget.onlyRetry ? 'もう一度解きたい問題はありません' : '問題がまだありません')),
      );
    }
    final body = switch (phase) {
      _Phase.asking when isPackId(question.id) => _packAsking(context, question),
      _Phase.asking => _asking(context, question),
      _Phase.result => _result(context, question),
      _Phase.milestone => _milestone(context),
    };
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, toolbarHeight: 8),
      body: SafeArea(top: false, child: body),
    );
  }

  Widget _header(BuildContext context, String title, ReviewQuestion question) {
    final book = JourneyProgress.from(s).bookOf(question.bookId);
    return Row(
      children: [
        const PeakMark(width: 40),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (book != null) Caption('${book.book.title}・第${book.stage}ステージ'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _layout({required List<Widget> content, required List<Widget> footer}) => Column(
    children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 10, 20, 12), children: content),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: footer),
      ),
    ],
  );

  Widget _asking(BuildContext context, ReviewQuestion question) {
    final c = JourneyColors.of(context);
    final sq = structured;
    final options = hasChoices ? [sq.a, sq.b, sq.c] : const <String>[];
    final ready = hasChoices ? choice != null : input.text.trim().isNotEmpty;
    return _layout(
      content: [
        _header(context, '今日の1問', question),
        const SizedBox(height: 16),
        JourneyCard(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Text(hasChoices ? sq.stem : question.question, style: headline(22, color: c.ink, height: 1.35)),
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < options.length; i++) ...[
          const SizedBox(height: 8),
          _OptionTile(
            letter: 'ABC'[i],
            text: options[i],
            state: choice == i ? _OptState.selected : _OptState.normal,
            onTap: saving ? null : () => setState(() => choice = i),
          ),
        ],
        if (!hasChoices) ...[
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('quiz_answer_field'),
            controller: input,
            maxLines: 3,
            minLines: 1,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: '答えを入力'),
          ),
        ],
        const SizedBox(height: 12),
        const Caption('正解でなくても先へ進めます。'),
      ],
      footer: [
        FilledButton(onPressed: ready && !saving ? answer : null, child: const Text('答える')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.muted),
          onPressed: () => Navigator.pop(context),
          child: const Text('今日はここまで'),
        ),
      ],
    );
  }

  Widget _packAsking(BuildContext context, ReviewQuestion question) {
    final c = JourneyColors.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
          child: Row(
            children: [
              Expanded(child: _header(context, '今日の1問', question)),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: c.muted),
                onPressed: () => Navigator.pop(context),
                child: const Text('今日はここまで'),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<QuestionUnit?>(
            future: _packUnit(question),
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              final unit = snap.data;
              if (unit == null) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('この問題を読み込めませんでした。問題集が削除されたかもしれません。'),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: nextQuestion, child: const Text('次の1問')),
                    ],
                  ),
                );
              }
              return UnitPlayer(
                key: ValueKey('quiz_pack_${question.id}'),
                unit: unit,
                finishLabel: '次の1問',
                onFinished: (answered) => _packReviewed(question, answered),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _result(BuildContext context, ReviewQuestion question) {
    final c = JourneyColors.of(context);
    final sq = structured;
    final correctIndex = hasChoices ? sq.correctIndex : -1;
    final recent = s.studyLog.length > 6 ? s.studyLog.sublist(s.studyLog.length - 6) : s.studyLog;
    final steps = [
      for (final e in recent) e.correct ? Footprint.understood : Footprint.attempted,
      Footprint.upcoming,
      Footprint.upcoming,
      Footprint.upcoming,
    ];
    return _layout(
      content: [
        _header(context, '答え合わせ', question),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          label: correct ? '正解' : '正答',
          child: _OptionTile(
            letter: '○',
            text: hasChoices ? '${'ABC'[correctIndex]}　${question.answer}' : question.answer,
            state: _OptState.correct,
          ),
        ),
        if (!correct) ...[
          const SizedBox(height: 8),
          Caption('あなたの答え：${hasChoices && choice != null ? [sq.a, sq.b, sq.c][choice!] : input.text.trim()}'),
        ],
        const SizedBox(height: 12),
        JourneyCard(
          sand: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Caption('足あと'),
              const SizedBox(height: 8),
              FootprintTrail(steps: steps, currentIndex: recent.isEmpty ? null : recent.length - 1),
              const SizedBox(height: 8),
              const Caption('朱＝理解できた　灰＝取り組んだ　白＝これから'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('このあとは？', style: headline(22, color: c.ink)),
      ],
      footer: [
        FilledButton(onPressed: nextQuestion, child: const Text('次の1問')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.muted),
          onPressed: () => Navigator.pop(context),
          child: const Text('今日はここまで'),
        ),
      ],
    );
  }

  Widget _milestone(BuildContext context) {
    final c = JourneyColors.of(context);
    final b = reached!;
    final finished = b.understood >= b.total;
    return _layout(
      content: [
        const SizedBox(height: 60),
        const Center(child: PeakMark(width: 170)),
        const SizedBox(height: 12),
        Caption(b.book.title, align: TextAlign.center),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            finished ? 'この問題集の\n終わりに着きました' : '第${b.stage}ステージに\n着きました',
            textAlign: TextAlign.center,
            style: headline(30, color: c.ink),
          ),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: '理解できた問題　'),
            TextSpan(text: '${b.understood}', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' / ${b.total}'),
          ]),
          textAlign: TextAlign.center,
        ),
        Caption('取り組んだ問題　${b.attempted}', align: TextAlign.center),
      ],
      footer: [
        FilledButton(
          onPressed: () {
            setState(() => reached = null);
            nextQuestion();
          },
          child: const Text('つぎへ進む'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.muted),
          onPressed: () => Navigator.pop(context),
          child: const Text('今日はここまで'),
        ),
      ],
    );
  }
}

enum _OptState { normal, selected, correct }

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.letter, required this.text, required this.state, this.onTap});
  final String letter, text;
  final _OptState state;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final selected = state == _OptState.selected;
    final ok = state == _OptState.correct;
    final accent = ok ? c.moss : c.verm;
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: Material(
        color: selected ? c.sand : c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(journeyRadius),
          side: BorderSide(color: selected || ok ? accent : c.line, width: selected || ok ? 2 : 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(journeyRadius),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected || ok ? accent : null,
                      border: Border.all(color: selected || ok ? accent : c.line, width: 1.5),
                    ),
                    child: Text(
                      letter,
                      style: TextStyle(fontSize: 13, color: selected ? c.onVerm : ok ? c.dot : c.ink),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
