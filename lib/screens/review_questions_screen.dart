import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../bridge.dart';
import '../review_question_parser.dart';
import '../theme/app_theme.dart';

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

String rate(int correct, int answers) =>
    answers == 0 ? '0%' : '${(correct * 100 / answers).toStringAsFixed(1)}%';

class ReviewCaptchaSettingsScreen extends StatefulWidget {
  const ReviewCaptchaSettingsScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;

  @override
  State<ReviewCaptchaSettingsScreen> createState() =>
      _ReviewCaptchaSettingsState();
}

class _ReviewCaptchaSettingsState extends State<ReviewCaptchaSettingsScreen> {
  AppSnapshot? data;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final value = await widget.bridge.loadSnapshot();
    if (mounted) setState(() => data = value);
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(title: const Text('出題設定')),
      body:
          d == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    '使用する問題冊子',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  if (d.journeyBooks.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('問題冊子がありません。先に問題冊子を追加してください。'),
                    ),
                  for (final b in d.journeyBooks)
                    CheckboxListTile(
                      title: Text(b.title),
                      value: d.selectedQuestionBookIds.contains(b.id),
                      onChanged: (value) async {
                        final ids = d.selectedQuestionBookIds.toSet();
                        value == true ? ids.add(b.id) : ids.remove(b.id);
                        await widget.bridge.setSelectedQuestionBookIds(ids);
                        await load();
                      },
                    ),
                  const Divider(),
                  const Text(
                    '1回のCheckpointで出題する問題数',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  for (final count in [1, 2, 3, 5])
                    RadioListTile<int>(
                      title: Text('$count問'),
                      value: count,
                      groupValue: d.reviewQuestionCount,
                      onChanged: (value) async {
                        await widget.bridge.setReviewQuestionCount(value!);
                        await load();
                      },
                    ),
                  if (d.selectedQuestionBookIds.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          '使用する問題冊子が設定されていません。この場合も対象アプリは開けます。',
                        ),
                      ),
                    ),
                ],
              ),
    );
  }
}

class QuestionBookDetailScreen extends StatefulWidget {
  const QuestionBookDetailScreen({
    super.key,
    required this.bridge,
    required this.bookId,
  });
  final NanishiniBridge bridge;
  final String bookId;
  @override
  State<QuestionBookDetailScreen> createState() =>
      _QuestionBookDetailScreenState();
}

class _QuestionBookDetailScreenState extends State<QuestionBookDetailScreen> {
  AppSnapshot? data;
  Future<void> load() async {
    final d = await widget.bridge.loadSnapshot();
    if (mounted) setState(() => data = d);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> editQuestion([ReviewQuestion? q]) async {
    final result = await questionDialog(context, q);
    if (result == null) return;
    if (q == null)
      await widget.bridge.addReviewQuestion(
        widget.bookId,
        result.$1,
        result.$2,
      );
    else
      await widget.bridge.updateReviewQuestion(
        q.copyWith(
          question: result.$1,
          answer: result.$2,
          isEnabled: result.$3,
        ),
      );
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final book =
        d.questionBooks.where((b) => b.id == widget.bookId).firstOrNull;
    if (book == null)
      return const Scaffold(body: Center(child: Text('冊子がありません')));
    final qs = d.reviewQuestions.where((q) => q.bookId == book.id).toList(),
        a = qs.fold(0, (v, q) => v + q.answerCount),
        c = qs.fold(0, (v, q) => v + q.correctCount);
    return Scaffold(
      appBar: AppBar(
        title: Text(book.title),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => action(v, book, qs.length),
            itemBuilder:
                (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('冊子名を編集')),
                  PopupMenuItem(value: 'delete', child: Text('冊子を削除')),
                ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editQuestion(),
        icon: const Icon(Icons.add),
        label: const Text('問題を追加'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Text('${qs.length}問　回答 $a回　正答 $c回　正答率 ${rate(c, a)}'),
          const Divider(height: 28),
          for (final q in qs)
            Card(
              child: ListTile(
                title: Text(StructuredQuestion.from(q.question,q.answer).stem),
                subtitle: Text(
                  '正解：${q.answer}\n${q.answerCount>0?'正答率 ${rate(q.correctCount, q.answerCount)}':''}',
                ),
                isThreeLine: true,
                onTap: () => editQuestion(q),
                trailing: Row(mainAxisSize:MainAxisSize.min,children:[if(!q.isEnabled)const Chip(label:Text('無効')),IconButton(tooltip:'削除',icon: const Icon(Icons.delete_outline),onPressed: () => deleteQuestion(q))]),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder:
                      (_) => ReviewQuestionBulkScreen(
                        bridge: widget.bridge,
                        books: d.questionBooks,
                        initialBookId: book.id,
                      ),
                ),
              );
              await load();
            },
            icon: const Icon(Icons.playlist_add),
            label: const Text('問題を一括登録'),
          ),
        ],
      ),
    );
  }

  Future<void> action(String v, QuestionBook b, int count) async {
    if (v == 'edit') {
      final s = await textDialog(context, '冊子名を編集', '冊子名', b.title);
      if (s != null) await widget.bridge.updateQuestionBook(b.id, s);
    } else {
      final ok = await confirm(
        context,
        '「${b.title}」を削除しますか？',
        'この冊子に含まれる$count問も削除されます。',
      );
      if (ok) {
        await widget.bridge.deleteQuestionBook(b.id);
        if (mounted) Navigator.pop(context);
        return;
      }
    }
    await load();
  }

  Future<void> deleteQuestion(ReviewQuestion q) async {
    if (await confirm(context, '問題を削除しますか？', q.question)) {
      await widget.bridge.deleteReviewQuestion(q.id);
      await load();
    }
  }
}

class ReviewQuestionBulkScreen extends StatefulWidget {
  const ReviewQuestionBulkScreen({
    super.key,
    required this.bridge,
    required this.books,
    this.initialBookId,
  });
  final NanishiniBridge bridge;
  final List<QuestionBook> books;
  final String? initialBookId;
  @override
  State<ReviewQuestionBulkScreen> createState() => _BulkState();
}

class _BulkState extends State<ReviewQuestionBulkScreen> {
  String input = '';
  List<ParsedReviewQuestion>? parsed;
  late String bookId = widget.initialBookId ?? widget.books.first.id;

  @override
  Widget build(BuildContext context) {
    final valid = parsed?.where((e) => e.isValid).toList() ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('問題を一括登録')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField(
            value: bookId,
            decoration: const InputDecoration(labelText: '追加先の冊子'),
            items: [
              for (final b in widget.books)
                DropdownMenuItem(value: b.id, child: Text(b.title)),
            ],
            onChanged: (v) => setState(() => bookId = v!),
          ),
          const SizedBox(height: 12),
          TextField(
            minLines: 10,
            maxLines: 18,
            onChanged: (value) => input = value,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '問 1+1\n答 2',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed:
                () =>
                    setState(() => parsed = ReviewQuestionParser.parse(input)),
            child: const Text('解析してプレビュー'),
          ),
          if (parsed != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('${parsed!.length}問を検出しました（登録可能 ${valid.length}問）'),
            ),
            for (final p in parsed!)
              ListTile(
                leading: Icon(
                  p.isValid ? Icons.check_circle : Icons.warning,
                  color: p.isValid ? JourneyColors.of(context).moss : JourneyColors.of(context).muted,
                ),
                title: Text(p.question),
                subtitle: Text(p.isValid ? '答：${p.answer}' : '正解がありません'),
              ),
            FilledButton(
              onPressed:
                  valid.isEmpty
                      ? null
                      : () async {
                        final now = DateTime.now().millisecondsSinceEpoch;
                        await widget.bridge.addReviewQuestions(bookId, [
                          for (final p in valid)
                            ReviewQuestion(
                              id: '',
                              bookId: bookId,
                              question: p.question,
                              answer: p.answer!,
                              createdAt: now,
                            ),
                        ]);
                        if (mounted) Navigator.pop(context);
                      },
              child: Text('${valid.length}問を登録'),
            ),
          ],
        ],
      ),
    );
  }
}

Future<String?> textDialog(
  BuildContext c,
  String title,
  String label, [
  String initial = '',
]) => showDialog<String>(
  context: c,
  builder:
      (_) => _TextInputDialog(title: title, label: label, initial: initial),
);
Future<bool> confirm(BuildContext c, String title, String body) async =>
    (await showDialog<bool>(
      context: c,
      builder:
          (d) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('削除'),
              ),
            ],
          ),
    )) ??
    false;
Future<(String, String, bool)?> questionDialog(
  BuildContext c,
  ReviewQuestion? q,
) => showDialog<(String, String, bool)>(
  context: c,
  builder: (_) => _QuestionInputDialog(question: q),
);

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.label,
    required this.initial,
  });
  final String title, label, initial;
  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late String value;
  @override
  void initState() {
    super.initState();
    value = widget.initial;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextFormField(
      initialValue: widget.initial,
      onChanged: (text) => value = text,
      autofocus: true,
      decoration: InputDecoration(labelText: widget.label),
      keyboardType: TextInputType.text,
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('キャンセル'),
      ),
      FilledButton(
        onPressed:
            () =>
                value.trim().isEmpty
                    ? null
                    : Navigator.pop(context, value.trim()),
        child: const Text('保存'),
      ),
    ],
  );
}

class _QuestionInputDialog extends StatefulWidget {
  const _QuestionInputDialog({required this.question});
  final ReviewQuestion? question;
  @override
  State<_QuestionInputDialog> createState() => _QuestionInputDialogState();
}

class _QuestionInputDialogState extends State<_QuestionInputDialog> {
  late String question, choiceA, choiceB, choiceC;
  late int correctChoice;
  late bool enabled;
  @override
  void initState() {
    super.initState();
    final parsed = StructuredQuestion.from(widget.question?.question ?? '', widget.question?.answer ?? '');
    question = parsed.stem; choiceA=parsed.a; choiceB=parsed.b; choiceC=parsed.c; correctChoice=parsed.correctIndex;
    enabled = widget.question?.isEnabled ?? true;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.question == null ? '問題を追加' : '問題を編集'),
    content: SingleChildScrollView(child:Column(mainAxisSize: MainAxisSize.min,children: [
        TextFormField(
          initialValue: question,
          onChanged: (value) => question = value,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '問題文',
          ),
        ),
        const SizedBox(height:10),
        for(final entry in [('A',choiceA),('B',choiceB),('C',choiceC)])Padding(padding:const EdgeInsets.only(bottom:10),child:TextFormField(initialValue:entry.$2,onChanged:(v){if(entry.$1=='A')choiceA=v;else if(entry.$1=='B')choiceB=v;else choiceC=v;},decoration:InputDecoration(labelText:'選択肢${entry.$1}'))),
        const Align(alignment:Alignment.centerLeft,child:Text('正解')),
        SegmentedButton<int>(segments:const[ButtonSegment(value:0,label:Text('A')),ButtonSegment(value:1,label:Text('B')),ButtonSegment(value:2,label:Text('C'))],selected:{correctChoice},onSelectionChanged:(v)=>setState(()=>correctChoice=v.first)),
        SwitchListTile(
          value: enabled,
          onChanged: (value) => setState(() => enabled = value),
          title: const Text('有効'),
        ),
      ])),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('キャンセル'),
      ),
      FilledButton(
        onPressed:
            () =>
                [question,choiceA,choiceB,choiceC].any((v)=>v.trim().isEmpty)
                    ? null
                    : Navigator.pop(context, (
                      '${question.trim()}\n選択肢A ${choiceA.trim()}\n選択肢B ${choiceB.trim()}\n選択肢C ${choiceC.trim()}',
                      [choiceA,choiceB,choiceC][correctChoice].trim(),
                      enabled,
                    )),
        child: const Text('保存'),
      ),
    ],
  );
}

class StructuredQuestion {
  const StructuredQuestion(this.stem,this.a,this.b,this.c,this.correctIndex);
  final String stem,a,b,c; final int correctIndex;
  static StructuredQuestion from(String raw,String answer){
    final options=<String>[];final stem=<String>[];final re=RegExp(r'^(?:選択肢\s*)?[A-CＡ-Ｃ][.．、:：)）\s]+(.+)$');
    for(final line in raw.split('\n')){final m=re.firstMatch(line.trim());if(m==null)stem.add(line);else options.add(m.group(1)!.trim());}
    if(options.length!=3)return StructuredQuestion(raw,'','','',0);
    final index=options.indexWhere((v)=>v.trim()==answer.trim());return StructuredQuestion(stem.join('\n').trim(),options[0],options[1],options[2],index<0?0:index);
  }
}
