import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../question_engine/question_engine.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';
import '../widgets/journey_ui.dart';
import 'question_player.dart';

const samplePackAsset = 'assets/question_packs/sample.cpq.json';

/// 同梱の見本（6形式＋自己採点）を読み込む。検証は問題エンジンの codec が行う。
Future<QuestionPack> loadSamplePack({AssetBundle? bundle}) async =>
    const QuestionPackCodec().decode(await (bundle ?? rootBundle).loadString(samplePackAsset));

/// 理解できたに数えるか（D-048）：正解、または自己採点で「できた」。一部正解は数えない。
bool countsAsUnderstood(QuestionAnswer answer, GradeResult result) =>
    result.grade == Grade.correct ||
    (result.grade == Grade.selfReviewed && answer is SelfReviewAnswer && answer.rating == SelfRating.correct);

/// Kotlin へ渡す索引（問題集ID・題名・問題のID と問題文）。
List<Map<String, Object?>> packIndexOf(List<QuestionPack> packs) => [
  for (final p in packs)
    {
      'packId': p.packId,
      'title': p.title,
      'questions': [for (final q in p.questions) {'id': q.id, 'prompt': q.prompt}],
    },
];

/// 問題集を最初から順に解く練習画面（TASK-004）。
///
/// [onAnswered] があれば答え合わせのたびに呼ぶ（取り込んだ問題集は旅の道に数える、D-048）。
/// 同梱の見本は記録しない。
class PackPracticeScreen extends StatefulWidget {
  const PackPracticeScreen({super.key, required this.load, this.onAnswered});
  final Future<QuestionPack> Function() load;
  final Future<void> Function(Question question, QuestionAnswer answer, GradeResult result)? onAnswered;

  @override
  State<PackPracticeScreen> createState() => _PackPracticeScreenState();
}

class _PackPracticeScreenState extends State<PackPracticeScreen> {
  late final Future<QuestionPack> pack = widget.load();
  int index = 0;
  final grades = <Grade>[];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<QuestionPack>(
          future: pack,
          builder: (context, snap) => Text(snap.data?.title ?? '問題集', overflow: TextOverflow.ellipsis),
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<QuestionPack>(
          future: pack,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('問題集を読み込めませんでした。'),
              );
            }
            final p = snap.data;
            if (p == null) return const Center(child: CircularProgressIndicator());
            if (index >= p.questions.length) return _summary(context, p);
            final question = p.questions[index];
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      Text('${index + 1} / ${p.questions.length}', key: const ValueKey('practice_progress')),
                      const SizedBox(width: 12),
                      Expanded(child: Caption(_typeLabel(question))),
                    ],
                  ),
                ),
                Expanded(
                  child: QuestionPlayer(
                    key: ValueKey('player_${question.id}'),
                    question: question,
                    reviewLabel: index + 1 < p.questions.length ? '次の問題へ' : '結果を見る',
                    onReviewed: (answer, result) {
                      widget.onAnswered?.call(question, answer, result).catchError((Object _) {});
                      setState(() {
                        grades.add(result.grade);
                        index++;
                      });
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, QuestionPack p) {
    final c = JourneyColors.of(context);
    int count(Grade g) => grades.where((x) => x == g).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        const Center(child: PeakMark(width: 72)),
        const SizedBox(height: 16),
        Text('${p.questions.length}問に取り組みました', key: const ValueKey('practice_done'), style: headline(24, color: c.ink), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        JourneyCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('正解 ${count(Grade.correct)}'),
              Text('一部正解 ${count(Grade.partial)}'),
              Text('ちがった ${count(Grade.incorrect)}'),
              Text('自己採点 ${count(Grade.selfReviewed) + count(Grade.ungraded)}'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (widget.onAnswered == null) const Caption('見本の結果は旅の道（理解できた数）には数えません。'),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('閉じる')),
      ],
    );
  }

  static String _typeLabel(Question q) => switch (q.type) {
    'single_choice' => '1つ選ぶ',
    'multiple_choice' => 'あてはまるものを選ぶ',
    'entry' => '入力する',
    'grid' => '表に入力する',
    'interaction' when q.data['mode'] == 'ordering' => '並べ替える',
    'interaction' => '分ける',
    'word_bank' => '語を選んで埋める',
    'self_review' => '取り組んで自己採点',
    _ => '',
  };
}
