import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge.dart';
import '../question_pack/model.dart';
import '../question_pack/player.dart';
import '../question_pack/prompt_builder.dart';
import '../question_pack/validator.dart';
import '../theme/app_theme.dart';
import '../widgets/journey_art.dart';

/// はじめの画面（D-058、`design/ui/v0.3/onboarding-rev3.html`）。
/// ①ようこそ ②あなたを知る（使用状況へのアクセス）③守るアプリ ④試してみる ⑤伸ばしたいこと
/// ⑥問題を作る（D-059：AIに作ってもらい、その場で取り込む。頭の回転は飛ばす）
/// ⑦こんな1問が出ます（作った問題の1問目） ⑧許可 ⑨完了。説明文に頼らず、絵と動きと実際の操作で伝える。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.bridge,
    required this.permissions,
    required this.onDone,
  });
  final NanishiniBridge bridge;
  final PermissionSummary permissions;
  final Future<void> Function() onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

/// 伸ばしたいことと、その見本の1問。
class _Kind {
  const _Kind(
    this.id,
    this.label,
    this.icon,
    this.badge,
    this.question,
    this.choices,
    this.answer, {
    this.subjects = false,
  });
  final String id, label, badge, question;
  final IconData icon;
  final List<String> choices;
  final int answer;
  final bool subjects;
}

const _kinds = [
  _Kind(
    'exam',
    '資格・検定',
    Icons.workspace_premium_rounded,
    '運転免許 問12',
    '一般道の法定速度は？',
    ['50km', '60km', '80km'],
    1,
  ),
  _Kind(
    'school',
    '受験・学校',
    Icons.school_rounded,
    '',
    '2kgに4Nの力。加速度は？',
    ['2m/s²', '8m/s²'],
    0,
    subjects: true,
  ),
  _Kind('language', '語学', Icons.translate_rounded, '', 'apple', [
    'りんご',
    'なし',
  ], 0),
  _Kind('brain', '頭の回転', Icons.calculate_rounded, '', '17 × 3 = ?', [
    '51',
    '54',
  ], 0),
];

/// 問題を作る画面：見出し、押すだけで入る候補、入力欄の例、AIに伝える範囲と難しさ。
const _makeCopy = <String, (String, List<String>, String, String, String)>{
  'exam': (
    'どの試験の\n問題を作る？',
    ['運転免許', 'ITパスポート', '宅建', 'FP3級'],
    '例：運転免許',
    'よく出るところ',
    '本番と同じくらい',
  ),
  'school': (
    'どの教科の\n問題を作る？',
    ['中学の数学', '高校の物理', '高校の英語', '大学受験の日本史'],
    '例：中学の数学',
    '教科書の基本',
    '定期テストくらい',
  ),
  'language': (
    '何語の\n問題を作る？',
    ['英単語', '韓国語', '中国語', 'スペイン語'],
    '例：英単語',
    'よく使う単語',
    'はじめて学ぶ人向け',
  ),
};

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  // 設定画面へ行って戻ると画面が作り直されることがあるので、進み具合はアプリが動いている間だけ覚えておく
  static int _savedStep = 0;
  static Set<String>? _savedChosen;
  static String _savedKind = 'exam';
  static String _savedExam = '';
  static bool _savedShared = false;
  static QuestionPack? _savedMade;

  late int _step = _savedStep;
  StartApps? _apps;
  late Set<String> _chosen = _savedChosen ?? {};
  late String _kind = _savedKind;
  late final _exam = TextEditingController(text: _savedExam);
  late bool _shared = _savedShared;
  QuestionPack? _made = _savedMade;
  String? _makeError;
  ValidationReport? _badReport;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadApps();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _exam.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadApps();
  }

  @override
  void didUpdateWidget(covariant OnboardingScreen old) {
    super.didUpdateWidget(old);
    // 許可を全部オンにして戻ってきたら、次の画面へ
    if (_step == 7 &&
        _permsDone(widget.permissions) &&
        !_permsDone(old.permissions)) {
      _go(8);
    }
  }

  bool _permsDone(PermissionSummary p) =>
      p.accessibilityEnabled && p.overlayEnabled && p.timerNotificationsEnabled;

  Future<void> _loadApps() async {
    try {
      final apps = await widget.bridge.loadStartApps();
      if (!mounted) return;
      final hadAccess = _apps?.usageAccess ?? false;
      setState(() {
        _apps = apps;
        if (_savedChosen == null || (apps.usageAccess && !hadAccess)) {
          _chosen = {
            for (final a in apps.apps)
              if (a.selected) a.packageName,
          };
          _savedChosen = _chosen;
        }
      });
      // 使用状況をオンにして戻ってきたら、守るアプリへ
      if (_step == 1 && apps.usageAccess && !hadAccess) _go(2);
    } catch (_) {}
  }

  void _go(int step) {
    setState(() => _step = step);
    _savedStep = step;
  }

  /// 頭の回転は問題を作らないので、見本から戻ると伸ばしたいことへ。
  void _back() => _go(_step == 6 && _kind == 'brain' ? 4 : _step - 1);

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('うまくいきませんでした。もう一度押してください')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<StartApp> get _chosenApps => [
    for (final a in _apps?.apps ?? const <StartApp>[])
      if (_chosen.contains(a.packageName)) a,
  ];
  int get _chosenMinutes => _chosenApps.fold(0, (s, a) => s + (a.minutes ?? 0));

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _welcome(),
      _usage(),
      _appsPage(),
      _TrialPage(apps: _chosenApps, onDone: () => _go(4)),
      _goal(),
      _make(),
      _sample(),
      _perms(),
      _done(),
    ];
    final canBack = _step > 0 && _step < 8;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canBack) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        canBack ? 56 : 24,
                        24,
                        20,
                      ),
                      child: KeyedSubtree(
                        key: ValueKey('onb_step_$_step'),
                        child: pages[_step],
                      ),
                    ),
                  ),
                  if (canBack)
                    Positioned(
                      left: 8,
                      top: 6,
                      child: IconButton(
                        key: const ValueKey('onb_back'),
                        tooltip: '前の画面へ',
                        icon: const Icon(Icons.chevron_left_rounded, size: 30),
                        onPressed: _back,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ① ようこそ
  Widget _welcome() {
    final c = JourneyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        const Center(child: PeakMark(width: 150)),
        const SizedBox(height: 22),
        Text(
          'チェックポイントへ\nようこそ',
          textAlign: TextAlign.center,
          style: headline(26, color: c.ink, height: 1.45),
        ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('onb_start'),
          onPressed: () => _go(1),
          child: const Text('はじめる'),
        ),
      ],
    );
  }

  // ② あなたを知る
  Widget _usage() {
    final c = JourneyColors.of(context);
    final granted = _apps?.usageAccess ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('あなたのことを知るために、', style: TextStyle(fontSize: 14, color: c.muted)),
        const SizedBox(height: 6),
        Text(
          'アプリを使った時間を\n見せてください',
          style: headline(23, color: c.ink, height: 1.5),
        ),
        const Spacer(),
        _SwitchPill(name: '使用状況へのアクセス', on: granted),
        const Spacer(),
        const _Promises(['見るのは、アプリごとの時間だけ', '画面の中身は読みません', 'スマホの外に出しません']),
        const SizedBox(height: 22),
        FilledButton(
          key: const ValueKey('onb_usage'),
          onPressed:
              _busy
                  ? null
                  : () =>
                      granted
                          ? _go(2)
                          : _run(widget.bridge.openUsageAccessSettings),
          child: Text(granted ? '次へ' : '設定を開く'),
        ),
      ],
    );
  }

  // ③ 守るアプリ
  Widget _appsPage() {
    final c = JourneyColors.of(context);
    final apps = _apps;
    if (apps == null) return const Center(child: CircularProgressIndicator());
    final n = _chosen.length;
    final maxMin = apps.apps.fold<int>(
      1,
      (m, a) => math.max(m, a.minutes ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (apps.apps.isEmpty) ...[
          Text(
            '守るアプリは\nあとで選べます',
            style: headline(24, color: c.ink, height: 1.4),
          ),
          const Spacer(),
        ] else ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: apps.usageAccess ? '先週、この$nつに\n' : 'この$nつを\n'),
                TextSpan(
                  text: apps.usageAccess ? _hours(_chosenMinutes) : '守ります',
                  style: TextStyle(color: apps.usageAccess ? c.verm : c.ink),
                ),
              ],
            ),
            style: headline(24, color: c.ink, height: 1.4),
          ),
          const SizedBox(height: 6),
          Text(
            '外したいものだけ押してください',
            style: TextStyle(fontSize: 13, color: c.muted),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              children: [
                Material(
                  color: c.card,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final a in apps.apps)
                        _AppPickRow(
                          app: a,
                          share: (a.minutes ?? 0) / maxMin,
                          selected: _chosen.contains(a.packageName),
                          onTap:
                              () => setState(() {
                                _chosen.contains(a.packageName)
                                    ? _chosen.remove(a.packageName)
                                    : _chosen.add(a.packageName);
                                _savedChosen = _chosen;
                              }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('onb_apps'),
          onPressed:
              _busy
                  ? null
                  : () => _run(() async {
                    if (apps.apps.isNotEmpty) {
                      await widget.bridge.setEnabledTargetPackages(_chosen);
                    }
                    _go(3);
                  }),
          child: Text(apps.apps.isEmpty || n == 0 ? '次へ' : 'この$nつを守る'),
        ),
      ],
    );
  }

  // ⑤ 伸ばしたいこと
  Widget _goal() {
    final c = JourneyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('いま、何を\n伸ばしたい？', style: headline(24, color: c.ink, height: 1.4)),
        const SizedBox(height: 22),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.25,
          children: [
            for (final k in _kinds)
              _ChoiceCard(
                key: ValueKey('goal_${k.id}'),
                selected: _kind == k.id,
                onTap: () => setState(() => _kind = _savedKind = k.id),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      k.icon,
                      size: 36,
                      color: _kind == k.id ? c.verm : c.ink,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      k.label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('onb_goal'),
          onPressed:
              _busy
                  ? null
                  : () => _run(() async {
                    await widget.bridge.setGoalKind(_kind);
                    _go(_kind == 'brain' ? 6 : 5);
                  }),
          child: const Text('これにする'),
        ),
      ],
    );
  }

  String get _prompt {
    final copy = _makeCopy[_kind] ?? _makeCopy['exam']!;
    return buildGenerationPrompt(
      PromptRequest(
        exam: _exam.text.trim(),
        scope: copy.$4,
        count: 10,
        level: copy.$5,
        types: const ['single'],
      ),
    );
  }

  /// プロンプトをコピーし、共有画面でAIのアプリへ渡す。共有画面が開けなくても、貼り付ければ使える。
  Future<void> _sendToAi(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    final opened = await widget.bridge.shareText(text);
    if (!mounted) return;
    setState(() => _shared = _savedShared = true);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('コピーしました。使っているAIに貼り付けてください')),
      );
    }
  }

  /// AIの答えをクリップボードから読み、検査して、通れば登録して見本へ。
  Future<void> _pasteFromAi() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    if (text.trim().isEmpty || text.trim() == _prompt.trim()) {
      setState(() {
        _makeError = 'AIの答えをコピーしてから押してください';
        _badReport = null;
      });
      return;
    }
    final report = validateQuestionPackText(text);
    if (!report.ok) {
      setState(() {
        _makeError = report.truncated ? '答えが途中で切れています' : 'うまく読めませんでした';
        _badReport = report;
      });
      return;
    }
    final data = report.data!;
    final pack = QuestionPack.fromJson(data);
    final name = _exam.text.trim();
    await widget.bridge.addQuestionPack(
      title: pack.title.isEmpty ? name : pack.title,
      exam: pack.exam.isEmpty ? name : pack.exam,
      questionCount: pack.questions.length,
      json: jsonEncode(data),
    );
    await widget.bridge.setJourneyGoal(JourneyGoal(examName: name));
    if (!mounted) return;
    setState(() {
      _made = _savedMade = pack;
      _makeError = null;
      _badReport = null;
    });
    _go(6);
  }

  // ⑥ 問題を作る（D-059）
  Widget _make() {
    final c = JourneyColors.of(context);
    final copy = _makeCopy[_kind] ?? _makeCopy['exam']!;
    final hasName = _exam.text.trim().isNotEmpty;
    final bad = _badReport;
    final name = _exam.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_shared) ...[
          // AIへ渡したあと：何をすればいいかを、AIの画面に見立てた絵で順に見せる
          Text(
            'AIの画面で\n3つだけやってください',
            style: headline(24, color: c.ink, height: 1.4),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$nameの問題・10問',
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ),
              TextButton(
                key: const ValueKey('onb_change'),
                onPressed:
                    _busy
                        ? null
                        : () => setState(() {
                          _shared = _savedShared = false;
                          _makeError = null;
                          _badReport = null;
                        }),
                child: const Text('試験を変える'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Expanded(child: _AiSteps()),
        ] else ...[
          Text(copy.$1, style: headline(24, color: c.ink, height: 1.4)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in copy.$2)
                ChoiceChip(
                  key: ValueKey('make_pick_$s'),
                  label: Text(s),
                  selected: _exam.text.trim() == s,
                  onSelected: (_) {
                    _exam.text = s;
                    setState(() => _savedExam = s);
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('onb_exam'),
            controller: _exam,
            decoration: InputDecoration(hintText: copy.$3),
            onChanged: (v) => setState(() => _savedExam = v),
          ),
          const Spacer(),
          const _AiRoute(),
          const Spacer(),
        ],
        if (_makeError != null) ...[
          Text(
            _makeError!,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.verm, fontWeight: FontWeight.w700),
          ),
          if (bad != null)
            TextButton(
              key: const ValueKey('onb_fix'),
              onPressed:
                  _busy ? null : () => _run(() => _sendToAi(bad.fixPrompt())),
              child: const Text('AIに直してもらう'),
            ),
          const SizedBox(height: 8),
        ],
        if (_shared) ...[
          FilledButton.icon(
            key: const ValueKey('onb_paste'),
            onPressed: _busy ? null : () => _run(_pasteFromAi),
            icon: const Icon(Icons.content_paste_rounded),
            label: const Text('AIの答えを貼り付ける'),
          ),
          TextButton(
            key: const ValueKey('onb_reshare'),
            onPressed:
                _busy || !hasName ? null : () => _run(() => _sendToAi(_prompt)),
            child: const Text('もう一度AIに頼む'),
          ),
        ] else
          FilledButton.icon(
            key: const ValueKey('onb_make'),
            onPressed:
                _busy || !hasName ? null : () => _run(() => _sendToAi(_prompt)),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('AIに作ってもらう'),
          ),
      ],
    );
  }

  // ⑦ こんな1問が出ます：作った問題の1問目を、そのまま解いてみる
  Widget _sample() {
    final made = _made;
    if (_kind == 'brain' || made == null || made.questions.isEmpty) {
      return _SamplePage(kind: _kind, onOk: () => _go(7));
    }
    final c = JourneyColors.of(context);
    final q = made.questions.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('こんな1問が出ます', style: headline(22, color: c.ink)),
        const SizedBox(height: 4),
        Text(
          '${made.exam.isEmpty ? made.title : made.exam}・${made.questions.length}問',
          style: TextStyle(fontSize: 13, color: c.muted),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: UnitPlayer(
            key: const ValueKey('onb_made_player'),
            unit: QuestionUnit(
              questions: [q],
              passage: q.passageId == null ? null : made.passages[q.passageId],
            ),
            finishLabel: '次へ',
            onFinished: (_) => _go(7),
          ),
        ),
        Text(
          'AIの正解はまちがうこともあります。本棚で確かめられます',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11.5, color: c.muted),
        ),
      ],
    );
  }

  // ⑧ 許可（1つずつ）
  Widget _perms() {
    final c = JourneyColors.of(context);
    final p = widget.permissions;
    final steps = [
      (
        'ユーザー補助',
        p.accessibilityEnabled,
        widget.bridge.openAccessibilitySettings,
        '同意して設定を開く',
      ),
      (
        '他のアプリの上に表示',
        p.overlayEnabled,
        widget.bridge.openOverlaySettings,
        '設定を開く',
      ),
      (
        '通知',
        p.timerNotificationsEnabled,
        widget.bridge.requestNotificationPermission,
        '許可する',
      ),
    ];
    final current = steps.indexWhere((s) => !s.$2);
    final n = _chosen.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          n > 0 ? 'この$nつを開いた時に\n気づけるようにします' : '守るアプリを開いた時に\n気づけるようにします',
          style: headline(22, color: c.ink, height: 1.45),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final a in _chosenApps.take(6))
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _AppIcon(app: a, size: 26),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (var i = 0; i < steps.length; i++)
              Expanded(
                child: Container(
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color:
                        steps[i].$2
                            ? c.moss.withValues(alpha: .2)
                            : i == current
                            ? c.verm
                            : c.sand,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    steps[i].$2 ? '✓' : steps[i].$1,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color:
                          steps[i].$2
                              ? c.moss
                              : i == current
                              ? c.onVerm
                              : c.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Spacer(),
        if (current >= 0) _SwitchPill(name: steps[current].$1, on: false),
        const Spacer(),
        const _Promises(['見るのは、どのアプリを開いたかだけ', '画面の文字や入力は読みません']),
        const SizedBox(height: 22),
        FilledButton(
          key: const ValueKey('onb_perm'),
          onPressed:
              _busy
                  ? null
                  : () => current < 0 ? _go(8) : _run(steps[current].$3),
          child: Text(current < 0 ? '次へ' : steps[current].$4),
        ),
      ],
    );
  }

  // ⑧ 完了
  Widget _done() {
    final c = JourneyColors.of(context);
    final kind = _kinds.firstWhere((k) => k.id == _kind);
    final usage = _apps?.usageAccess ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Spacer(),
        Center(
          child: CircleAvatar(
            radius: 36,
            backgroundColor: c.moss.withValues(alpha: .2),
            child: Icon(Icons.check_rounded, size: 40, color: c.moss),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          '準備できました',
          textAlign: TextAlign.center,
          style: headline(24, color: c.ink),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              _SummaryRow(
                '守るアプリ',
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final a in _chosenApps.take(6))
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _AppIcon(app: a, size: 20),
                      ),
                  ],
                ),
              ),
              if (usage && _chosenMinutes > 0)
                _SummaryRow('先週', Text(_hours(_chosenMinutes))),
              _SummaryRow(
                '1問',
                Text(
                  _kind == 'brain'
                      ? '計算'
                      : _made == null
                      ? kind.label
                      : '${_made!.exam.isEmpty ? _made!.title : _made!.exam}・${_made!.questions.length}問',
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('accept_intro_button'),
          onPressed:
              _busy
                  ? null
                  : () => _run(() async {
                    await widget.bridge.acceptIntro();
                    _savedStep = 0;
                    _savedChosen = null;
                    _savedExam = '';
                    _savedShared = false;
                    _savedMade = null;
                    await widget.onDone();
                  }),
          child: const Text('ホームへ'),
        ),
      ],
    );
  }
}

String _hours(int minutes) =>
    minutes >= 60 ? '${(minutes / 60).round()}時間' : '$minutes分';
String _duration(int minutes) =>
    minutes >= 60
        ? '${minutes ~/ 60}時間${(minutes % 60).toString().padLeft(2, '0')}分'
        : '$minutes分';

bool _still(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.app, this.size = 34});
  final StartApp app;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child:
          app.iconBytes != null
              ? Image.memory(app.iconBytes!, width: size, height: size)
              : Container(
                width: size,
                height: size,
                color: c.teal,
                alignment: Alignment.center,
                child: Text(
                  app.label.isEmpty ? '?' : app.label.characters.first,
                  style: TextStyle(
                    color: c.card,
                    fontWeight: FontWeight.w900,
                    fontSize: size * .4,
                  ),
                ),
              ),
    );
  }
}

class _AppPickRow extends StatelessWidget {
  const _AppPickRow({
    required this.app,
    required this.share,
    required this.selected,
    required this.onTap,
  });
  final StartApp app;
  final double share;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return InkWell(
      key: ValueKey('pick_${app.packageName}'),
      onTap: onTap,
      child: Semantics(
        checked: selected,
        label: app.label,
        child: Opacity(
          opacity: selected ? 1 : .55,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                _AppIcon(app: app, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                      if (app.minutes != null) ...[
                        const SizedBox(height: 4),
                        FractionallySizedBox(
                          widthFactor: share.clamp(.04, 1.0),
                          child: Container(
                            height: 5,
                            decoration: BoxDecoration(
                              color: selected ? c.verm : c.hair,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (app.minutes != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    _duration(app.minutes!),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: c.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? c.verm : Colors.transparent,
                    border:
                        selected ? null : Border.all(color: c.hair, width: 2),
                  ),
                  child:
                      selected
                          ? Icon(Icons.check_rounded, size: 15, color: c.onVerm)
                          : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Promises extends StatelessWidget {
  const _Promises(this.lines);
  final List<String> lines;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(
              children: [
                Icon(Icons.check_rounded, size: 16, color: c.moss),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l,
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 設定でオンにする切り替えを、機種によらない形で見せる（権限の名前＋アプリ名＋切り替えが入る動き）。
class _SwitchPill extends StatefulWidget {
  const _SwitchPill({required this.name, required this.on});
  final String name;
  final bool on;
  @override
  State<_SwitchPill> createState() => _SwitchPillState();
}

class _SwitchPillState extends State<_SwitchPill>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context) || widget.on) {
      _a.value = 1;
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Column(
      children: [
        Text(
          '「${widget.name}」で',
          style: TextStyle(fontSize: 13, color: c.muted),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(99),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .12),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.sand,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const PeakMark(width: 24),
              ),
              const SizedBox(width: 12),
              Text('チェックポイント', style: headline(16, color: c.ink)),
              const SizedBox(width: 14),
              AnimatedBuilder(
                animation: _a,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(
                    ((_a.value - .3) / .15).clamp(0.0, 1.0),
                  );
                  return Container(
                    width: 52,
                    height: 30,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Color.lerp(c.hair, c.verm, t),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    alignment: Alignment.lerp(
                      Alignment.centerLeft,
                      Alignment.centerRight,
                      t,
                    ),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: c.card,
                        shape: BoxShape.circle,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? c.verm : c.hair,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Semantics(selected: selected, button: true, child: child),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);
  final String label;
  final Widget value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Text(
          label,
          style: TextStyle(
            color: JourneyColors.of(context).muted,
            fontSize: 13,
          ),
        ),
        const Spacer(),
        value,
      ],
    ),
  );
}

// ④ 試してみる：本物と同じ画面を順に通す（D-058）。
// ホーム → 開く前の1問（ゲートと同じ UnitPlayer）→ このあとは？ → 何しに開く？ → どれくらい使う？
// → 終わったらどこに戻る？ → 使う（数秒に縮める）→ 時間切れ（本物と同じ確認）→ 戻ってこられました
enum _Phase { home, question, after, purpose, time, back, using, expired, done }

const _trialPurposes = ['連絡', '調べ事', '作業', '見る・聞く', '娯楽・休憩'];
const _trialReturns = ['アプリ開発', '勉強', '読書'];

class _TrialPage extends StatefulWidget {
  const _TrialPage({required this.apps, required this.onDone});
  final List<StartApp> apps;
  final VoidCallback onDone;
  @override
  State<_TrialPage> createState() => _TrialPageState();
}

class _TrialPageState extends State<_TrialPage>
    with SingleTickerProviderStateMixin {
  _Phase _phase = _Phase.home;
  String _purpose = '';
  int _minutes = 15;
  String _return = '勉強';
  late final AnimationController _use;

  @override
  void initState() {
    super.initState();
    _use = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _phase = _Phase.expired);
      }
    });
  }

  static final _unit = QuestionUnit(
    questions: [
      ChoiceQuestion(
        id: 'trial',
        question: '日本で一番高い山は？',
        explanation: '富士山（3776m）。2番目は北岳です。',
        multiple: false,
        options: const [
          ChoiceOption('北岳', false),
          ChoiceOption('富士山', true),
          ChoiceOption('槍ヶ岳', false),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    _use.dispose();
    super.dispose();
  }

  void _to(_Phase p) => setState(() => _phase = p);

  void _open() {
    _to(_Phase.using);
    if (_still(context)) {
      _to(_Phase.expired);
    } else {
      _use.forward(from: 0);
    }
  }

  StartApp? get _app => widget.apps.isEmpty ? null : widget.apps.first;
  String get _label => _app?.label ?? 'アプリ';

  static const _sheetPhases = {
    _Phase.question,
    _Phase.after,
    _Phase.purpose,
    _Phase.time,
    _Phase.back,
  };

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final fast =
        _still(context) ? Duration.zero : const Duration(milliseconds: 220);
    final onApp = _phase != _Phase.home && _phase != _Phase.done;
    // スマホの枠：中で起きていることが「スマホの上の出来事」だと分かるように
    return Container(
      decoration: BoxDecoration(
        color: c.ink,
        borderRadius: BorderRadius.circular(34),
      ),
      padding: const EdgeInsets.all(7),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(27),
        child: Column(
          children: [
            Container(
              color: onApp ? Colors.white : Color.lerp(c.paper, c.teal, .3),
              padding: const EdgeInsets.fromLTRB(18, 7, 18, 5),
              child: Row(
                children: [
                  Text(
                    '9:41',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.signal_cellular_alt_rounded,
                    size: 13,
                    color: c.ink,
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.battery_full_rounded, size: 13, color: c.ink),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (onApp)
                    _fakeApp(c)
                  else
                    KeyedSubtree(key: ValueKey(_phase), child: _body(c)),
                  // 開く前の確認は、開こうとしたアプリの上に重なって出る
                  if (_sheetPhases.contains(_phase)) ...[
                    const ColoredBox(color: Color(0x73000000)),
                    TweenAnimationBuilder<double>(
                      key: const ValueKey('sheet'),
                      tween: Tween(begin: 1, end: 0),
                      duration: fast,
                      curve: Curves.easeOutCubic,
                      builder:
                          (context, v, child) => FractionalTranslation(
                            translation: Offset(0, v),
                            child: child,
                          ),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: .9,
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.paper,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(24),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: .3),
                                  blurRadius: 24,
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: AnimatedSwitcher(
                              duration: fast,
                              child: KeyedSubtree(
                                key: ValueKey(_phase),
                                child: _body(c),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (_phase == _Phase.using || _phase == _Phase.expired)
                    _body(c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 開こうとしたアプリの画面（中身は灰色の箱で、どのアプリにも見えるように）。
  Widget _fakeApp(JourneyColors c) => Container(
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (_app != null) _AppIcon(app: _app!, size: 24),
            const SizedBox(width: 8),
            Text(
              _label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF222222),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < 3; i++) ...[
          Container(
            height: 90,
            decoration: BoxDecoration(
              color: const Color(0xFFE6E6E6),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 6),
          Container(height: 9, width: 160, color: const Color(0xFFEDEDED)),
          const SizedBox(height: 14),
        ],
      ],
    ),
  );

  Widget _body(JourneyColors c) => switch (_phase) {
    _Phase.home => _home(c),
    // 本物のゲートと同じ部品で1問を出す
    _Phase.question => Container(
      color: c.paper,
      padding: const EdgeInsets.only(top: 8),
      child: UnitPlayer(
        unit: _unit,
        finishLabel: '次へ',
        header: Row(
          children: [
            const PeakMark(width: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$_label の前に、1問',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        onFinished: (_) => _to(_Phase.after),
      ),
    ),
    _Phase.after => _OverlayPage(
      children: [
        const Spacer(),
        const Center(child: PeakMark(width: 84)),
        const SizedBox(height: 14),
        Text(
          'このあとは？',
          textAlign: TextAlign.center,
          style: headline(24, color: c.ink),
        ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('trial_study'),
          onPressed: () => _to(_Phase.done),
          child: const Text('勉強を続ける'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('trial_use'),
          onPressed: () => _to(_Phase.purpose),
          child: Text('$_labelを使う'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: c.muted),
          onPressed: () => _to(_Phase.done),
          child: const Text('今は開かない'),
        ),
      ],
    ),
    _Phase.purpose => _OverlayPage(
      children: [
        _OverlayHeader(
          app: _app,
          label: _label,
          title: '何しに開く？',
          subtitle: 'まずジャンルを選んでください',
        ),
        for (final p in _trialPurposes)
          _OverlayChoice(
            key: ValueKey('trial_purpose_$p'),
            label: p,
            onTap: () {
              _purpose = p;
              _to(_Phase.time);
            },
          ),
      ],
    ),
    _Phase.time => _OverlayPage(
      children: [
        _OverlayHeader(
          app: _app,
          label: _label,
          title: 'どれくらい使う？',
          subtitle: _purpose,
        ),
        Text(
          'よく使う時間',
          style: TextStyle(
            fontSize: 13,
            color: c.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (final m in const [5, 10, 15, 30])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: m == 5 ? 0 : 8),
                  child: _OverlayChoice(
                    key: ValueKey('trial_time_$m'),
                    label: '$m分',
                    selected: _minutes == m,
                    center: true,
                    onTap: () => setState(() => _minutes = m),
                  ),
                ),
              ),
          ],
        ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('trial_time_ok'),
          onPressed: () => _to(_Phase.back),
          child: Text('$_minutes分にする'),
        ),
      ],
    ),
    _Phase.back => _OverlayPage(
      children: [
        _OverlayHeader(
          app: _app,
          label: _label,
          title: '終わったらどこに戻る？',
          subtitle: '$_purpose ・ $_minutes分',
        ),
        for (final r in _trialReturns)
          _OverlayChoice(
            key: ValueKey('trial_return_$r'),
            label: _return == r ? '✓ $r' : r,
            onTap: () => setState(() => _return = r),
          ),
        const Spacer(),
        FilledButton(
          key: const ValueKey('trial_open'),
          onPressed: _open,
          child: Text('$_labelを開く'),
        ),
      ],
    ),
    _Phase.using => Stack(
      children: [
        // 通知の残り時間（本物は通知に出る）を数秒で減らす
        Positioned(
          top: 14,
          left: 14,
          right: 14,
          child: AnimatedBuilder(
            animation: _use,
            builder: (context, _) {
              final left = (_minutes * 60 * (1 - _use.value)).round();
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .15),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const PeakMark(width: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _purpose,
                        style: TextStyle(fontSize: 13, color: c.ink),
                      ),
                    ),
                    Text(
                      '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
    // 本物の時間切れの確認と同じ並び
    _Phase.expired => Container(
      color: Colors.black.withValues(alpha: .35),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.paper,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.hair),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$_minutes分たちました', style: headline(23, color: c.ink)),
            const SizedBox(height: 4),
            Text(_label, style: TextStyle(fontSize: 14, color: c.muted)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '開いた目的　「$_purpose」',
                style: TextStyle(fontSize: 13, color: c.ink),
              ),
            ),
            const SizedBox(height: 14),
            Text('この目的は？', style: headline(20, color: c.ink)),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('trial_achieved'),
              onPressed: () => _to(_Phase.done),
              child: const Text('達成した'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final m in const [5, 10])
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: m == 5 ? 0 : 8),
                      child: OutlinedButton(
                        onPressed: null,
                        child: Text('+$m分'),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const ValueKey('trial_derailed'),
              onPressed: () => _to(_Phase.done),
              child: const Text('脱線した'),
            ),
            const SizedBox(height: 10),
            Text(
              'チェックポイント：$_return',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
          ],
        ),
      ),
    ),
    _Phase.done => Container(
      color: c.paper,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.flag_rounded, size: 52, color: c.verm),
          const SizedBox(height: 12),
          Text(
            '$_returnに戻ろう',
            textAlign: TextAlign.center,
            style: headline(22, color: c.ink),
          ),
          const SizedBox(height: 22),
          FilledButton(
            key: const ValueKey('trial_next'),
            onPressed: widget.onDone,
            child: const Text('次へ'),
          ),
        ],
      ),
    ),
  };

  Widget _home(JourneyColors c) {
    final others = widget.apps.skip(1).take(3).toList();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(c.paper, c.teal, .3)!, c.paper],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: c.ink,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'ためしに押してみて',
              style: TextStyle(
                color: c.paper,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Row(
            children: [
              _HomeApp(
                key: const ValueKey('trial_app'),
                label: _label,
                icon: _app == null ? null : _AppIcon(app: _app!, size: 50),
                pulse: true,
                onTap: () => _to(_Phase.question),
              ),
              for (final a in others)
                _HomeApp(label: a.label, icon: _AppIcon(app: a, size: 50)),
              for (var i = others.length; i < 3; i++)
                const Expanded(child: SizedBox()),
            ],
          ),
          const Spacer(),
          Container(
            height: 64,
            decoration: BoxDecoration(
              color: c.card.withValues(alpha: .7),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final i in [
                  Icons.call_rounded,
                  Icons.mail_rounded,
                  Icons.map_rounded,
                  Icons.photo_camera_rounded,
                ])
                  Icon(i, color: c.muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 開く前のオーバーレイ（Kotlin）と同じ見た目の1ページ。
class _OverlayPage extends StatelessWidget {
  const _OverlayPage({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    color: JourneyColors.of(context).paper,
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _OverlayHeader extends StatelessWidget {
  const _OverlayHeader({
    required this.app,
    required this.label,
    required this.title,
    this.subtitle,
  });
  final StartApp? app;
  final String label, title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (app != null) Center(child: _AppIcon(app: app!, size: 48)),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: c.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Text(title, style: headline(21, color: c.ink)),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: TextStyle(fontSize: 13, color: c.muted)),
          ],
        ],
      ),
    );
  }
}

class _OverlayChoice extends StatelessWidget {
  const _OverlayChoice({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.center = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool selected, center;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: center ? 0 : 8),
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? c.verm : c.line,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: center ? Alignment.center : Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(label, style: TextStyle(fontSize: 15, color: c.ink)),
          ),
        ),
      ),
    );
  }
}

class _HomeApp extends StatefulWidget {
  const _HomeApp({
    super.key,
    required this.label,
    this.icon,
    this.pulse = false,
    this.onTap,
  });
  final String label;
  final Widget? icon;
  final bool pulse;
  final VoidCallback? onTap;
  @override
  State<_HomeApp> createState() => _HomeAppState();
}

class _HomeAppState extends State<_HomeApp>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _HomeApp old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.pulse && !_still(context)) {
      if (!_a.isAnimating) _a.repeat();
    } else {
      _a.stop();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    return Expanded(
      child: Semantics(
        button: widget.onTap != null,
        label: widget.onTap != null ? '${widget.label}を開く' : widget.label,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (widget.pulse)
                      AnimatedBuilder(
                        animation: _a,
                        builder:
                            (context, _) => Container(
                              width: 54 + 14 * _a.value,
                              height: 54 + 14 * _a.value,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: c.verm.withValues(alpha: 1 - _a.value),
                                  width: 3,
                                ),
                              ),
                            ),
                      ),
                    widget.icon ??
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: c.verm,
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: c.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ⑥ こんな1問が出ます：選んだ目標の形の1問で、押す→1問→正解→開く の動きを流す。下の見本で選び直せる
class _SamplePage extends StatefulWidget {
  const _SamplePage({required this.kind, required this.onOk});
  final String kind;
  final VoidCallback onOk;
  @override
  State<_SamplePage> createState() => _SamplePageState();
}

class _SamplePageState extends State<_SamplePage>
    with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) {
      _a.value = .5;
    } else if (!_a.isAnimating) {
      _a.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _SamplePage old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind && !_still(context)) {
      _a.forward(from: 0).then((_) => _a.repeat());
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final k = _kinds.firstWhere((e) => e.id == widget.kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('こんな1問が出ます', style: headline(22, color: c.ink)),
        const SizedBox(height: 14),
        SizedBox(
          height: 170,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AnimatedBuilder(
              animation: _a,
              builder: (context, _) {
                final v = _a.value;
                final cardIn =
                    Curves.easeOut.transform(
                      ((v - .04) / .06).clamp(0.0, 1.0),
                    ) *
                    (1 -
                        Curves.easeIn.transform(
                          ((v - .62) / .08).clamp(0.0, 1.0),
                        ));
                final ok = v > .3;
                final open =
                    ((v - .64) / .1).clamp(0.0, 1.0) *
                    (1 - ((v - .94) / .06).clamp(0.0, 1.0));
                return Stack(
                  children: [
                    Positioned.fill(child: Container(color: c.sand)),
                    Positioned.fill(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final col in [c.verm, c.ink, c.teal])
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 5),
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: col,
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12 - 170 * (1 - cardIn),
                      child: _QuestionCard(kind: k, highlight: ok, big: true),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: open,
                          child: Container(color: c.verm),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 10),
        FilledButton(
          key: const ValueKey('onb_sample'),
          onPressed: widget.onOk,
          child: const Text('これでいい'),
        ),
      ],
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.kind,
    this.highlight = false,
    this.big = false,
  });
  final _Kind kind;
  final bool highlight, big;
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    final fs = big ? 13.0 : 11.0;
    final choices = big ? kind.choices : kind.choices.take(2).toList();
    return Container(
      padding: EdgeInsets.all(big ? 12 : 4),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (kind.badge.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                border: Border.all(color: c.verm),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                kind.badge,
                style: TextStyle(
                  fontSize: fs - 2,
                  color: c.verm,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (kind.subjects)
            Row(
              children: [
                for (final sj in ['国', '数', '英', '理'])
                  Container(
                    margin: const EdgeInsets.only(right: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: sj == '理' ? c.teal : c.sand,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      sj,
                      style: TextStyle(
                        fontSize: fs - 2,
                        color: sj == '理' ? c.card : c.ink,
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 3),
          Text(
            kind.question,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize:
                  fs + (kind.id == 'language' || kind.id == 'brain' ? 2 : 0),
              fontWeight: FontWeight.w700,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              for (var i = 0; i < choices.length; i++)
                Expanded(
                  child: Container(
                    margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: highlight && i == kind.answer ? c.moss : null,
                      border: Border.all(
                        color: highlight && i == kind.answer ? c.moss : c.hair,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      choices[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: fs - 1,
                        color: highlight && i == kind.answer ? c.onVerm : c.ink,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// このアプリ → AI → このアプリ の往復を絵で見せる。
class _AiRoute extends StatelessWidget {
  const _AiRoute();
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    Widget node(Widget child, bool on) => Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: on ? c.verm : c.hair, width: on ? 2 : 1),
      ),
      child: child,
    );
    Widget arrow(bool on, String label) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_forward_rounded, color: on ? c.verm : c.hair),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: on ? c.verm : c.muted,
              fontWeight: on ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
    return Row(
      children: [
        node(const PeakMark(width: 34), true),
        arrow(true, 'たのむ'),
        node(Icon(Icons.auto_awesome_rounded, size: 30, color: c.teal), false),
        arrow(false, 'コピーして戻る'),
        node(const PeakMark(width: 34), false),
      ],
    );
  }
}

/// AIへ渡したあとにやること3つ。AIの画面に見立てた小さな絵（送信ボタン、答えのコピー、このアプリのボタン）と並べる。
class _AiSteps extends StatelessWidget {
  const _AiSteps();
  @override
  Widget build(BuildContext context) {
    final c = JourneyColors.of(context);
    Widget mark(IconData icon) => Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: c.verm, shape: BoxShape.circle),
      child: Icon(icon, size: 17, color: c.onVerm),
    );
    Widget step(int n, String title, String sub, Widget picture) => Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: c.ink,
            child: Text(
              '$n',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: c.card,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                Text(sub, style: TextStyle(fontSize: 12, color: c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 92, height: 54, child: picture),
        ],
      ),
    );
    Widget frame(List<Widget> children) => Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: c.paper,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.hair),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: children,
      ),
    );
    Widget line(double w) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w,
      child: Container(
        height: 5,
        decoration: BoxDecoration(
          color: c.hair,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
    return ListView(
      children: [
        step(
          1,
          '送信する',
          '頼む文はもう入っています',
          frame([
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(width: 50, child: line(1)),
            ),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 18,
                    decoration: BoxDecoration(
                      border: Border.all(color: c.hair),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                mark(Icons.arrow_upward_rounded),
              ],
            ),
          ]),
        ),
        const SizedBox(height: 8),
        step(
          2,
          '答えの「コピー」を押す',
          '{ } で始まる長い答えが出ます',
          frame([
            Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      line(.9),
                      const SizedBox(height: 4),
                      line(.7),
                      const SizedBox(height: 4),
                      line(.8),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                mark(Icons.copy_rounded),
              ],
            ),
          ]),
        ),
        const SizedBox(height: 8),
        step(
          3,
          'ここに戻って貼り付ける',
          '下の赤いボタンを押します',
          Center(
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: c.verm,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.content_paste_rounded,
                size: 18,
                color: c.onVerm,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
