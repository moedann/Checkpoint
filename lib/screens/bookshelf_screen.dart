import 'package:flutter/material.dart';

import '../bridge.dart';
import '../journey.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_ui.dart';
import 'journey_goal_editor.dart';
import 'question_pack_screens.dart';
import 'quiz_screen.dart';
import 'review_questions_screen.dart';

/// 本棚（UI設計 v0.3 §4、D-051）。
///
/// 上の段＝使っている本（開く前の1問と［出発する］に出る）、下の段＝休ませている本。
/// 旧形式の冊子も AI で作った問題集も同じ本として並べる。追加の入口は「本を増やす」1つ。
class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;
  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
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

  Future<void> openBook(BookProgress b) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BookScreen(bridge: widget.bridge, bookId: b.book.id)));
    await load();
  }

  Future<void> openAdd() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AddBookScreen(bridge: widget.bridge)));
    await load();
  }

  Future<void> editGoal(AppSnapshot d) async {
    if (await showJourneyGoalEditor(context, widget.bridge, d.journey)) await load();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final progress = JourneyProgress.from(d);
    final using = progress.books.where((b) => b.inUse).toList();
    final resting = progress.books.where((b) => !b.inUse).toList();
    final days = daysUntilExam(d.journey, DateTime.now());
    // 文字が大きい時は、縦書きの背表紙は読みにくいので行の一覧にする（§4）。
    // accessibleNavigation は使わない：このアプリ自身のユーザー補助サービスが有効だと常に true になり、
    // 本棚が一覧になってしまった（2026-11-20 実機）。TalkBack では背表紙のラベルを読み上げる。
    final asList = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              InkWell(
                key: const ValueKey('shelf_goal'),
                onTap: () => editGoal(d),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(d.journey.hasExam ? '${d.journey.examName}の本棚' : '本棚', style: headline(24, color: JourneyColors.of(context).ink)),
                      ),
                      if (days != null) Caption('試験まであと$days日'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _ShelfLabel(left: '使っている本', right: using.isEmpty ? null : '開く前の1問はここから'),
              asList
                  ? _BookList(books: using, onOpen: openBook, onAdd: openAdd)
                  : _Shelf(books: using, onOpen: openBook, onAdd: openAdd, height: 196),
              if (resting.isNotEmpty) ...[
                const SizedBox(height: 20),
                const _ShelfLabel(left: '休ませている本'),
                asList ? _BookList(books: resting, onOpen: openBook) : _Shelf(books: resting, onOpen: openBook, height: 150),
              ],
              if (progress.books.isEmpty) ...[
                const SizedBox(height: 16),
                const Caption('まだ本がありません。「＋ 本を増やす」から、AIに作ってもらうか、自分で書けます。'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ShelfLabel extends StatelessWidget {
  const _ShelfLabel({required this.left, this.right});
  final String left;
  final String? right;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(children: [Expanded(child: Caption(left)), if (right != null) Caption(right!)]),
  );
}

/// 本の色（背表紙）。id から決め、同じ本はいつも同じ色。
Color bookColor(BuildContext context, String id) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  const light = [Color(0xFF8C3B22), Color(0xFF2F5450), Color(0xFF3D4A63), Color(0xFF5C5A3A), Color(0xFF7A6A4E)];
  const night = [Color(0xFFA04E33), Color(0xFF3C6A64), Color(0xFF4D5C7A), Color(0xFF6E6C49), Color(0xFF8C7B5C)];
  final i = id.codeUnits.fold(0, (v, u) => (v * 31 + u) & 0x7fffffff) % light.length;
  return (dark ? night : light)[i];
}

const _bookInk = Color(0xFFF7F0E2);

String _bookLabel(BookProgress b) =>
    '${b.book.title}、${b.total}問、理解できた${b.understood}、取り組んだ${b.attempted}、${b.inUse ? '使っている' : '休ませている'}';

class _Shelf extends StatelessWidget {
  const _Shelf({required this.books, required this.onOpen, this.onAdd, required this.height});
  final List<BookProgress> books;
  final void Function(BookProgress) onOpen;
  final VoidCallback? onAdd;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Container(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.m1b, width: 7))),
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        children: [
          for (final b in books) ...[_Spine(book: b, onTap: () => onOpen(b), maxHeight: height - 6), const SizedBox(width: 6)],
          if (onAdd != null) _AddSpine(onTap: onAdd!, height: (height - 46).clamp(80, 160).toDouble()),
        ],
      ),
    );
  }
}

class _Spine extends StatelessWidget {
  const _Spine({required this.book, required this.onTap, required this.maxHeight});
  final BookProgress book;
  final VoidCallback onTap;
  final double maxHeight;
  @override
  Widget build(BuildContext context) {
    final b = book;
    // 高さは問題数で3段階、幅は少しずつ変える（同じ形が並ばないように）。
    final h = (b.total >= 40 ? maxHeight - 4 : b.total >= 15 ? maxHeight - 20 : maxHeight - 40).clamp(80, 400).toDouble();
    final w = 40.0 + (b.book.id.hashCode.abs() % 3) * 5;
    final vertical = b.book.title.characters.map((ch) => ch == 'ー' || ch == '－' || ch == '-' ? '｜' : ch).join('\n');
    return Align(
      alignment: Alignment.bottomCenter,
      child: Semantics(
        button: true,
        label: _bookLabel(b),
        excludeSemantics: true,
        child: Opacity(
          opacity: b.inUse ? 1 : .72,
          child: Material(
            key: ValueKey('book_${b.book.id}'),
            color: bookColor(context, b.book.id),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(2)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: w,
                height: h,
                child: Stack(
                  children: [
                    Positioned(left: 0, right: 0, top: 7, child: Container(height: 1, color: Colors.white.withValues(alpha: .35))),
                    Positioned.fill(
                      top: 12,
                      bottom: 22,
                      child: ClipRect(
                        child: Text(
                          vertical,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.clip,
                          style: const TextStyle(color: _bookInk, fontSize: 13, fontWeight: FontWeight.w700, height: 1.12),
                        ),
                      ),
                    ),
                    Positioned(left: 7, right: 7, bottom: 7, child: _SpineGauge(book: b)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpineGauge extends StatelessWidget {
  const _SpineGauge({required this.book});
  final BookProgress book;
  @override
  Widget build(BuildContext context) {
    final t = book.total == 0 ? 1 : book.total;
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: .22))),
            FractionallySizedBox(widthFactor: (book.attempted / t).clamp(0, 1).toDouble(), child: ColoredBox(color: Colors.white.withValues(alpha: .55))),
            FractionallySizedBox(widthFactor: (book.understood / t).clamp(0, 1).toDouble(), child: const ColoredBox(color: Color(0xFFF2B08F))),
          ],
        ),
      ),
    );
  }
}

class _AddSpine extends StatelessWidget {
  const _AddSpine({required this.onTap, required this.height});
  final VoidCallback onTap;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Semantics(
        button: true,
        label: '本を増やす',
        excludeSemantics: true,
        child: InkWell(
          key: const ValueKey('shelf_add'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: DashedBox(
            color: c.line,
            child: SizedBox(
              width: 46,
              height: height,
              child: Center(child: Text('＋\n本\nを\n増\nや\nす', textAlign: TextAlign.center, style: TextStyle(color: c.muted, height: 1.15, fontSize: 13))),
            ),
          ),
        ),
      ),
    );
  }
}

/// 点線の枠。
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _DashPainter(color), child: child);
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, (d + 5).clamp(0, m.length).toDouble()), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

/// 文字が大きい時の本の一覧（背表紙の代わり）。
class _BookList extends StatelessWidget {
  const _BookList({required this.books, required this.onOpen, this.onAdd});
  final List<BookProgress> books;
  final void Function(BookProgress) onOpen;
  final VoidCallback? onAdd;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in books)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              key: ValueKey('book_${b.book.id}'),
              color: c.card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.hair)),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onOpen(b),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(width: 8, height: 44, decoration: BoxDecoration(color: bookColor(context, b.book.id), borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.book.title, style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 4),
                            TwoToneBar(total: b.total, attempted: b.attempted, understood: b.understood),
                            Caption('理解できた ${b.understood}・取り組んだ ${b.attempted}／${b.total}問'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (onAdd != null) OutlinedButton(key: const ValueKey('shelf_add'), onPressed: onAdd, child: const Text('＋ 本を増やす')),
      ],
    );
  }
}

/// 本の画面（§4）。使う／休ませるはここで切り替える。
class BookScreen extends StatefulWidget {
  const BookScreen({super.key, required this.bridge, required this.bookId});
  final NanishiniBridge bridge;
  final String bookId;
  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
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

  // 取り込んだ問題集の本の ID は問題集の ID そのもの（PackJourney.books）。isPackId は問題の ID 用なので使わない（2026-11-20 実機：削除できなかった）。
  bool get isPack => data?.questionPacks.any((p) => p.id == widget.bookId) ?? false;

  Future<void> setUse(bool use) async {
    final ids = data!.selectedQuestionBookIds.toSet();
    use ? ids.add(widget.bookId) : ids.remove(widget.bookId);
    await widget.bridge.setSelectedQuestionBookIds(ids);
    await load();
  }

  Future<void> solve({bool onlyRetry = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => QuizScreen(bridge: widget.bridge, initial: data!, bookId: widget.bookId, onlyRetry: onlyRetry)),
    );
    await load();
  }

  Future<void> openQuestions() async {
    final d = data!;
    if (isPack) {
      final summary = d.questionPacks.where((p) => p.id == widget.bookId).firstOrNull;
      if (summary == null) return;
      final deleted = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => QuestionPackDetailScreen(bridge: widget.bridge, summary: summary)));
      if (deleted == true && mounted) {
        Navigator.pop(context);
        return;
      }
    } else {
      await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuestionBookDetailScreen(bridge: widget.bridge, bookId: widget.bookId)));
    }
    await load();
  }

  Future<void> addQuestion() async {
    final r = await questionDialog(context, null);
    if (r == null) return;
    await widget.bridge.addReviewQuestion(widget.bookId, r.$1, r.$2);
    await load();
  }

  Future<void> menu(String v, BookProgress b) async {
    if (v == 'rename') {
      final s = await textDialog(context, '本の名前を変える', '名前', b.book.title);
      if (s != null) await widget.bridge.updateQuestionBook(b.book.id, s);
      await load();
      return;
    }
    final ok = await confirm(context, '「${b.book.title}」を削除しますか？', 'この本の${b.total}問と、その記録も削除されます。元に戻せません。');
    if (!ok) return;
    isPack ? await widget.bridge.deleteQuestionPack(b.book.id) : await widget.bridge.deleteQuestionBook(b.book.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final b = JourneyProgress.from(d).bookOf(widget.bookId);
    if (b == null) return Scaffold(appBar: AppBar(), body: const Center(child: Text('この本は見つかりません')));
    final c = JourneyColors.of(context);
    final cover = bookColor(context, b.book.id);
    final retry = d.journeyQuestions.where((q) => q.bookId == b.book.id && q.isEnabled && q.lastCorrect == false).length;
    final pack = isPack ? d.questionPacks.where((p) => p.id == b.book.id).firstOrNull : null;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: cover,
        foregroundColor: _bookInk,
        title: const Text('本棚'),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('book_menu'),
            onSelected: (v) => menu(v, b),
            itemBuilder: (_) => [
              if (!isPack) const PopupMenuItem(value: 'rename', child: Text('名前を変える')),
              const PopupMenuItem(value: 'delete', child: Text('削除する')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            color: cover,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(b.book.title, style: headline(21, color: _bookInk))),
                const SizedBox(height: 4),
                Text(
                  [if (isPack) 'AIで作った本' else '自分で作った本', if (pack != null && pack.exam.isNotEmpty) pack.exam, '${b.total}問'].join('・'),
                  style: TextStyle(color: _bookInk.withValues(alpha: .85), fontSize: 13),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Num(label: '理解できた', value: b.understood, color: c.verm),
                    const SizedBox(width: 24),
                    _Num(label: '取り組んだ', value: b.attempted, color: c.ink),
                    const SizedBox(width: 24),
                    _Num(label: '全部で', value: b.total, color: c.ink),
                  ],
                ),
                const SizedBox(height: 10),
                TwoToneBar(total: b.total, attempted: b.attempted, understood: b.understood),
                const SizedBox(height: 18),
                // 空の本は「問題を足す」が主役。問題がある本は「解く」が主役で、足すは横の控えめなボタン（2026-11-20 実機：足す場所が見つからない）。
                if (b.total == 0 && !isPack)
                  FilledButton.icon(
                    key: const ValueKey('book_add'),
                    onPressed: addQuestion,
                    icon: const Icon(Icons.add),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    label: const Text('問題を足す'),
                  )
                else ...[
                  FilledButton(
                    key: const ValueKey('book_solve'),
                    onPressed: b.total == 0 ? null : () => solve(),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    child: Text(b.total == 0 ? 'まだ問題がありません' : 'この本で解く'),
                  ),
                  if (!isPack) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const ValueKey('book_add'),
                      onPressed: addQuestion,
                      icon: const Icon(Icons.add),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      label: const Text('問題を足す'),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  key: const ValueKey('book_use'),
                  segments: const [
                    ButtonSegment(value: true, label: Text('使う')),
                    ButtonSegment(value: false, label: Text('休ませる')),
                  ],
                  selected: {b.inUse},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) => setUse(v.first),
                ),
                const SizedBox(height: 4),
                Caption(b.inUse ? '開く前の1問と［出発する］に、この本の問題が出ます。' : 'この本の問題は、開く前の1問に出ません。'),
                const SizedBox(height: 12),
                _Row(
                  key: const ValueKey('book_retry'),
                  title: 'もう一度解きたい問題',
                  value: '$retry',
                  onTap: retry == 0 ? null : () => solve(onlyRetry: true),
                ),
                _Row(key: const ValueKey('book_questions'), title: isPack ? '問題の一覧と練習' : '問題の一覧と編集', value: '${b.total}', onTap: openQuestions),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Caption(label), Text('$value', style: headline(26, color: color, height: 1.1))],
  );
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.title, this.value, this.onTap});
  final String title;
  final String? value;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.hair))),
        child: Row(
          children: [
            Expanded(child: Text(title)),
            if (value != null) Text(value!, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (onTap != null) ...[const SizedBox(width: 8), const Caption('→')],
          ],
        ),
      ),
    );
  }
}

/// 本を増やす（§4）。追加の入口はここだけ。形式ではなく状況で選ぶ。
class AddBookScreen extends StatelessWidget {
  const AddBookScreen({super.key, required this.bridge});
  final NanishiniBridge bridge;

  Future<void> _write(BuildContext context) async {
    final snapshot = await bridge.loadSnapshot();
    if (!context.mounted) return;
    final books = snapshot.questionBooks;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('write_new_book'),
                title: const Text('新しい本を作る'),
                subtitle: const Text('名前を付けて、問題を1問ずつ入れる'),
                onTap: () async {
                  Navigator.pop(sheet);
                  final name = await textDialog(context, '新しい本', '本の名前');
                  if (name == null) return;
                  await bridge.addQuestionBook(name);
                  final s = await bridge.loadSnapshot();
                  final created = s.questionBooks.where((b) => b.title == name).fold<QuestionBook?>(null, (v, b) => v == null || b.createdAt > v.createdAt ? b : v);
                  if (created != null && context.mounted) {
                    await Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => QuestionBookDetailScreen(bridge: bridge, bookId: created.id)));
                  }
                },
              ),
              ListTile(
                key: const ValueKey('write_bulk'),
                title: const Text('まとめて貼り付ける'),
                subtitle: Text(books.isEmpty ? '先に本を1冊作ってください' : '「問」「答」の形の文章から、まとめて入れる'),
                enabled: books.isNotEmpty,
                onTap: () {
                  Navigator.pop(sheet);
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ReviewQuestionBulkScreen(bridge: bridge, books: books)));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('本を増やす')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          _Option(
            key: const ValueKey('add_ai'),
            title: 'AIに作ってもらう',
            body: 'ChatGPT などに問題を作ってもらい、そのまま本にする',
            steps: const ['1 頼む文をコピー', '2 答えを貼る'],
            primary: true,
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuestionPackPromptScreen(bridge: bridge))),
          ),
          _Option(
            key: const ValueKey('add_file'),
            title: 'ファイルを開く',
            body: '人からもらった本や、保存した .json を開く',
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => QuestionPackImportScreen(bridge: bridge))),
          ),
          _Option(
            key: const ValueKey('add_write'),
            title: '自分で書く',
            body: '問題と答えを自分で入れる。まとめて貼り付けもできる',
            onTap: () => _write(context),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({super.key, required this.title, required this.body, required this.onTap, this.steps = const [], this.primary = false});
  final String title, body;
  final List<String> steps;
  final bool primary;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: primary ? c.verm : c.line, width: 1.5)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Caption(body),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const Caption('→'),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                          decoration: BoxDecoration(color: c.sand, borderRadius: BorderRadius.circular(999)),
                          child: Text(steps[i], style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
