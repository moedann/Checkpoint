import 'dart:math';

import 'bridge.dart';

/// 旅のモデル（design/ui/v0.2/UI_DESIGN.md §2）。
///
/// - 山＝めざす検定、道＝使用中の問題集すべてを通した進み。
/// - 取り組んだ＝答え合わせを見た問題。理解できた＝直近の回答が正解の問題（仮の定義）。
/// - 道が進むのは理解できた分だけ。ステージは20問ごと。
const questionsPerStage = 20;

class BookProgress {
  const BookProgress({
    required this.book,
    required this.total,
    required this.attempted,
    required this.understood,
    required this.inUse,
  });

  final QuestionBook book;
  final int total, attempted, understood;
  final bool inUse;

  int get stageCount => max(1, (total / questionsPerStage).ceil());

  /// いまのステージ（1始まり）。理解できた数が20の倍数に届くと次へ進む。
  int get stage => min(stageCount, understood ~/ questionsPerStage + 1);
}

class JourneyProgress {
  const JourneyProgress({required this.books});

  factory JourneyProgress.from(AppSnapshot s) {
    final books = [
      for (final book in s.journeyBooks)
        () {
          final qs = s.journeyQuestions.where((q) => q.bookId == book.id && q.isEnabled);
          return BookProgress(
            book: book,
            total: qs.length,
            attempted: qs.where((q) => q.attempted).length,
            understood: qs.where((q) => q.understood).length,
            inUse: s.selectedQuestionBookIds.contains(book.id),
          );
        }(),
    ];
    return JourneyProgress(books: books);
  }

  final List<BookProgress> books;

  Iterable<BookProgress> get inUse => books.where((b) => b.inUse);
  int get total => inUse.fold(0, (v, b) => v + b.total);
  int get attempted => inUse.fold(0, (v, b) => v + b.attempted);
  int get understood => inUse.fold(0, (v, b) => v + b.understood);
  bool get hasQuestions => total > 0;

  /// 道の進み（0〜1）。理解できた分だけ。
  double get fraction => total == 0 ? 0 : understood / total;

  /// 道の上の区切りの数（20問ごと）。
  int get stageCount => max(1, (total / questionsPerStage).ceil());

  BookProgress? bookOf(String bookId) =>
      books.where((b) => b.book.id == bookId).firstOrNull;
}

/// 開く前・ホームの1問で次に出す問題。使用中の問題集から、まだ理解できていない問題を優先する。
/// [bookId] を渡すと、その本だけから選ぶ（使う／休ませるに関係なく）。
ReviewQuestion? pickNextQuestion(AppSnapshot s, {String? previousId, Random? random, String? bookId}) {
  final rng = random ?? Random();
  final enabled = s.journeyQuestions
      .where((q) => q.isEnabled && (bookId == null ? s.selectedQuestionBookIds.contains(q.bookId) : q.bookId == bookId))
      .toList();
  if (enabled.isEmpty) return null;
  var pool = enabled.where((q) => !q.understood).toList();
  if (pool.isEmpty) pool = enabled;
  if (pool.length > 1) pool = pool.where((q) => q.id != previousId).toList();
  return pool[rng.nextInt(pool.length)];
}

/// Kotlin の ReviewAnswerEvaluator と同じ判定（前後の空白・連続空白・大文字小文字を無視）。
bool isAnswerCorrect(String input, String answer) => _normalize(input) == _normalize(answer);
String _normalize(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

class DayStudy {
  const DayStudy(this.day, this.attempted, this.understood);
  final DateTime day;

  /// その日に答えた問題の数（同じ問題は1つと数える）
  final int attempted;

  /// その日の最後の回答が正解だった問題の数
  final int understood;
}

class WeekStudy {
  const WeekStudy(this.days, this.attempted, this.understood);
  final List<DayStudy> days;
  final int attempted, understood;
}

DayStudy studyOn(List<StudyAnswer> log, DateTime day) {
  final d = _day(day);
  final last = <String, bool>{};
  for (final e in log) {
    if (_day(DateTime.fromMillisecondsSinceEpoch(e.answeredAt)) == d) last[e.questionId] = e.correct;
  }
  return DayStudy(d, last.length, last.values.where((v) => v).length);
}

/// 月曜はじまりの今週。数字は「その週に答えた問題」と「その週の最後の回答が正解の問題」。
WeekStudy studyThisWeek(List<StudyAnswer> log, DateTime now) {
  final monday = _day(now).subtract(Duration(days: now.weekday - 1));
  final days = [for (var i = 0; i < 7; i++) studyOn(log, monday.add(Duration(days: i)))];
  final end = monday.add(const Duration(days: 7));
  final last = <String, bool>{};
  for (final e in log) {
    final t = DateTime.fromMillisecondsSinceEpoch(e.answeredAt);
    if (!t.isBefore(monday) && t.isBefore(end)) last[e.questionId] = e.correct;
  }
  return WeekStudy(days, last.length, last.values.where((v) => v).length);
}

/// 今週（月曜はじまり）に時間切れで［戻る］を選んだ回数。
int returnedThisWeek(List<int> returnedAt, DateTime now) {
  final monday = _day(now).subtract(Duration(days: now.weekday - 1));
  final end = monday.add(const Duration(days: 7));
  return returnedAt.where((ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    return !t.isBefore(monday) && t.isBefore(end);
  }).length;
}

/// 試験日までの日数。試験日が無い・過ぎた時は null。
int? daysUntilExam(JourneyGoal goal, DateTime now) {
  final day = goal.examDay;
  if (day == null) return null;
  final diff = _day(day).difference(_day(now)).inDays;
  return diff < 0 ? null : diff;
}

const _weekdays = ['月', '火', '水', '木', '金', '土', '日'];
String weekdayLabel(DateTime d) => _weekdays[d.weekday - 1];
String japaneseDate(DateTime d) => '${d.month}月${d.day}日（${weekdayLabel(d)}）';
