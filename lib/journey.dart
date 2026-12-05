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

/// 道の上の1日（D-052）。解いた問題の数と、チェックポイントした（目的を決めて開いた）回数。
class TrailDay {
  const TrailDay(this.day, this.attempted, this.checkpoints);
  final DateTime day;
  final int attempted, checkpoints;
}

/// ホームの試験までの道（UI設計 v0.3 §3、D-052）。
///
/// ふもと＝試験を決めた日、山頂＝試験日。いまの場所は経過日数で決まり、勉強の量では動かない。
/// 試験日が無い時は直近30日を道にし、山頂は出さない。
class Trail {
  const Trail({required this.start, required this.totalDays, required this.todayIndex, required this.days, required this.hasSummit});

  final DateTime start;

  /// ふもとから山頂までの日数（区間の数）。
  final int totalDays;

  /// 今日の区間（0始まり）。試験日を過ぎたら totalDays。
  final int todayIndex;

  /// ふもとから今日までの日（todayIndex + 1 個、試験日を過ぎたら totalDays + 1 個まで）。
  final List<TrailDay> days;
  final bool hasSummit;

  TrailDay get today => days.last;

  static const windowDays = 30;

  factory Trail.of(JourneyGoal goal, List<StudyAnswer> log, Map<DateTime, int> checkpointsByDay, DateTime now) {
    final today = _day(now);
    final exam = goal.examDay == null ? null : _day(goal.examDay!);
    DateTime start;
    int total;
    if (exam == null) {
      start = today.subtract(const Duration(days: windowDays - 1));
      total = windowDays;
    } else {
      start = goal.startDay == null ? today : _day(goal.startDay!);
      // ふもとは今日より後にも、試験日以降にも置かない。
      if (start.isAfter(today)) start = today;
      if (!start.isBefore(exam)) start = exam.subtract(const Duration(days: 1));
      total = exam.difference(start).inDays;
    }
    final index = today.difference(start).inDays.clamp(0, exam == null ? total - 1 : total);
    final days = [
      for (var i = 0; i <= index; i++)
        () {
          final d = start.add(Duration(days: i));
          return TrailDay(d, studyOn(log, d).attempted, checkpointsByDay[d] ?? 0);
        }(),
    ];
    return Trail(start: start, totalDays: total, todayIndex: index, days: days, hasSummit: exam != null);
  }
}

/// 道に描く期間の、日ごとのチェックポイントの回数（月ごとの記録から集める）。
Future<Map<DateTime, int>> loadTrailCheckpoints(NanishiniBridge bridge, DateTime from, DateTime to) async {
  final out = <DateTime, int>{};
  var y = from.year, m = from.month;
  var guard = 0;
  while ((y < to.year || (y == to.year && m <= to.month)) && guard++ < 24) {
    final month = await bridge.loadMonthlyDashboard(y, m);
    for (final d in month.daily) {
      if (d.purposeCount > 0) out[DateTime(y, m, d.day)] = d.purposeCount;
    }
    if (m == 12) {
      y++;
      m = 1;
    } else {
      m++;
    }
  }
  return out;
}

/// 今週（月曜はじまり）の時刻の数。
int countThisWeek(List<int> times, DateTime now) => returnedThisWeek(times, now);

/// 日ごとの「理解できた」問題の数の推移（その日の終わりに、直近の答えが正解だった問題の数）。
/// [ids] に入っている問題だけを数える（使っている本の問題）。
List<int> understoodHistory(List<StudyAnswer> log, Set<String> ids, DateTime start, DateTime today) {
  final from = _day(start), to = _day(today);
  final sorted = [...log.where((e) => ids.contains(e.questionId))]..sort((a, b) => a.answeredAt.compareTo(b.answeredAt));
  final last = <String, bool>{};
  final out = <int>[];
  var i = 0;
  for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
    final end = d.add(const Duration(days: 1)).millisecondsSinceEpoch;
    while (i < sorted.length && sorted[i].answeredAt < end) {
      last[sorted[i].questionId] = sorted[i].correct;
      i++;
    }
    out.add(last.values.where((v) => v).length);
  }
  return out;
}

/// 「試験に間に合う？」の見通し（UI設計 v0.3 §5 の1枚目）。
class PaceForecast {
  const PaceForecast({required this.total, required this.understood, required this.history, required this.start, this.exam, this.reachOn, this.perDay});
  final int total, understood;
  final List<int> history;
  final DateTime start;
  final DateTime? exam;

  /// 今のペースで全問に届く日。ペースが無い時は null。
  final DateTime? reachOn;

  /// 試験日までに全問へ届くのに要る1日の問題数（間に合わない時だけ）。
  final int? perDay;

  bool get done => total > 0 && understood >= total;
  bool get inTime => reachOn != null && (exam == null || !reachOn!.isAfter(exam!));

  /// このままの時、試験日に理解できている数。
  int? get atExam {
    if (exam == null || history.length < 2) return null;
    final pace = (understood - history.first) / (history.length - 1);
    final left = exam!.difference(start.add(Duration(days: history.length - 1))).inDays;
    return (understood + pace * left).floor().clamp(0, total);
  }

  factory PaceForecast.of(AppSnapshot s, DateTime now) {
    final today = _day(now);
    final ids = s.journeyQuestions.where((q) => q.isEnabled && s.selectedQuestionBookIds.contains(q.bookId)).map((q) => q.id).toSet();
    final total = ids.length;
    final exam = s.journey.examDay == null ? null : _day(s.journey.examDay!);
    var start = s.journey.startDay == null ? null : _day(s.journey.startDay!);
    // ふもとが無い・新しすぎる時は、最初に答えた日から数える（最大で90日前まで）
    final first = s.studyLog.where((e) => ids.contains(e.questionId)).fold<int?>(null, (v, e) => v == null || e.answeredAt < v ? e.answeredAt : v);
    final firstDay = first == null ? today : _day(DateTime.fromMillisecondsSinceEpoch(first));
    if (start == null || firstDay.isBefore(start)) start = firstDay;
    if (today.difference(start).inDays > 90) start = today.subtract(const Duration(days: 90));
    if (start.isAfter(today)) start = today;
    final history = understoodHistory(s.studyLog, ids, start, today);
    final understood = s.journeyQuestions.where((q) => ids.contains(q.id) && q.understood).length;
    final elapsed = history.length - 1;
    final gained = understood - history.first;
    DateTime? reachOn;
    if (understood >= total) {
      reachOn = today;
    } else if (elapsed >= 1 && gained > 0) {
      final daysNeeded = ((total - understood) * elapsed / gained).ceil();
      reachOn = today.add(Duration(days: daysNeeded));
    }
    int? perDay;
    if (exam != null && total > understood && (reachOn == null || reachOn.isAfter(exam))) {
      final left = exam.difference(today).inDays;
      perDay = left <= 0 ? null : ((total - understood) / left).ceil();
    }
    return PaceForecast(total: total, understood: understood, history: history, start: start, exam: exam, reachOn: reachOn, perDay: perDay);
  }
}
