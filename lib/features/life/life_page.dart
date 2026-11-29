import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/di/service_locator.dart';
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../you/you_page.dart';
import '../../core/life/day_learning.dart';
import '../../core/life/health.dart';
import '../../core/life/wake_check.dart';
import '../today/day_shape.dart' show DayBlockInfo, blocksForWeekday;
import 'routine_sheet.dart';
import 'try_sheet.dart';

/// Your whole life on one page (plan F28, GL7, F17): your picture, where each
/// area stands, what you are trying, your rules, ideas parked for later and
/// your wins. At most one question at a time, and only one that changes
/// something. Nothing here has to be done.
class LifePage extends StatefulWidget {
  final LifeRepository? repo;
  const LifePage({super.key, this.repo});

  @override
  State<LifePage> createState() => _LifePageState();
}

class _LifePageState extends State<LifePage> {
  late final LifeRepository _repo = widget.repo ?? getIt<LifeRepository>();
  Json? _d;
  String? _error;
  // Health Connect: its state and what it shows (steps, sleep, workouts).
  String _health = 'unavailable';
  List<String> _healthLines = const [];
  // Questions put away for now on this visit ("Not now").
  final Set<String> _later = {};
  // The early-morning question after a routine change (RC6, RC9), and today's saved wake.
  WakeCheck? _wake;
  int? _savedWake;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _loadHealth() async {
    final st = await Health.status();
    final week = st == 'granted' || st == 'some' ? await Health.read() : null;
    if (mounted) setState(() => (_health = st, _healthLines = week?.lines() ?? const []));
  }

  Future<void> _loadWake() async {
    try {
      final target = await DayLearning.wakeTarget();
      if (target == null) return;
      final now = DateTime.now();
      final blocks = blocksForWeekday(await _repo.daySchedule(), now.weekday % 7);
      final saved = blocks.isEmpty ? null : blocks.first.start;
      final nights = await DayLearning.nights(days: 15) ?? const <Night>[];
      final w = wakeCheck(nights: nights, savedWake: saved, wakeTarget: target, now: now);
      final show = w != null && !await WakeCheckStore.asked(w.kind, now);
      if (mounted) setState(() => (_wake = show ? w : null, _savedWake = saved));
    } catch (_) {
      // No nights, offline, or an older server: nothing to ask.
    }
  }

  /// The answer to the early-morning question. Each says what changed, once.
  Future<Json> _answerWake(WakeCheck w, String choice) async {
    final now = DateTime.now();
    await WakeCheckStore.markAsked(w.kind, now);
    setState(() => _wake = null);
    if (choice == 'GOOD') {
      await DayLearning.setWakeTarget(null);
      return {'message': 'Kept. ${clockOf(w.wake)} is your usual wake time.'};
    }
    if (choice == 'TRY') return {'message': 'Kept as it is. Ally looks again in two weeks.'};
    final saved = _savedWake ?? w.wake;
    final before = await WakeCheckStore.before();
    final to = choice == 'SLOWER' ? saved + 30 : (before ?? saved + 30);
    final all = await _repo.daySchedule();
    final sched = blocksForWeekday(all, now.weekday % 7);
    if (sched.isEmpty) return {'message': "Couldn't find your day to change it."};
    final end = sched.last.end;
    // Office days and hours stay exactly as they are.
    final days = <int>[];
    DayBlockInfo? office;
    for (var d = 0; d < 7; d++) {
      final o = blocksForWeekday(all, d).where((x) => x.block == 'OFFICE').firstOrNull;
      if (o != null) {
        days.add(d);
        office ??= o;
      }
    }
    await _repo.setDayBasics(
      wake: hhmmOf(to),
      sleep: hhmmOf(end < 12 * 60 ? end + 24 * 60 : end),
      officeDays: days,
      officeStart: office == null ? null : hhmmOf(office.start),
      officeEnd: office == null ? null : hhmmOf(office.end),
    );
    if (choice == 'BACK') {
      await DayLearning.setWakeTarget(null);
      await WakeCheckStore.setBefore(null);
      return {'message': 'Back to waking at ${clockOf(to)}. Nothing else changed.'};
    }
    return {'message': 'Up at ${clockOf(to)} for now, a gentler step.'};
  }

  Future<void> _load() async {
    _loadHealth();
    _loadWake();
    try {
      final d = await _repo.life();
      if (mounted) setState(() => (_d = d, _error = null));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.statusCode == 404 ? 'This needs the latest server.' : e.message);
    }
  }

  List<Json> _list(String key) => ((_d?[key] as List?) ?? const []).whereType<Json>().toList();

  /// Runs a change, shows what happened with Undo, and reloads.
  Future<void> _act(BuildContext themed, Future<Json> Function() job) async {
    try {
      final r = await job();
      await _load();
      if (!themed.mounted) return;
      final undo = r['activityId'] as String?;
      showAllyToast(themed, '${r['message'] ?? 'Done.'}', onUndo: undo == null ? null : () => _undo(themed, undo));
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  Future<void> _undo(BuildContext themed, String id) async {
    try {
      await _repo.undo(id);
      await _load();
    } on ApiException catch (e) {
      if (themed.mounted) showAllyToast(themed, e.message);
    }
  }

  /// A few words typed in a sheet.
  Future<String?> _ask(BuildContext themed, String title, String hint, {String initial = '', int lines = 1}) => showAllySheet<String>(
        themed,
        builder: (ctx) {
          var typed = initial;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: AllyType.h2(color: ctx.ac.ink)),
            const SizedBox(height: Sp.x3),
            TextFormField(
              initialValue: initial,
              autofocus: true,
              minLines: lines,
              maxLines: lines + 4,
              maxLength: lines > 1 ? 2000 : 200,
              textCapitalization: TextCapitalization.sentences,
              style: AllyType.body(color: ctx.ac.ink),
              decoration: InputDecoration(hintText: hint, counterText: ''),
              onChanged: (v) => typed = v,
            ),
            const SizedBox(height: Sp.x3),
            AllyButton('Keep', wide: true, onPressed: () => Navigator.of(ctx).pop(typed.trim())),
          ]);
        },
      );

  Future<void> _editVision(BuildContext themed) async {
    final now = (_d?['vision'] as Json?)?['text'] as String? ?? '';
    final text = await _ask(themed, 'Your picture', 'Where you want to be in a few years, in your words', initial: now, lines: 3);
    if (text == null || text.length < 3 || text == now || !themed.mounted) return;
    await _act(themed, () async => {'message': 'Kept your picture.', 'activityId': await _repo.setVision(text)});
  }

  Future<void> _park(BuildContext themed) async {
    final t = await _ask(themed, 'Park an idea', 'Kept safe, back in a month (or say "in 2 weeks")');
    if (t == null || t.length < 2 || !themed.mounted) return;
    await _act(themed, () async {
      final r = await _repo.parkIdea(t);
      return {'message': 'Parked. Back ${r['when'] ?? 'in a month'}.', 'activityId': r['activityId']};
    });
  }

  Future<void> _win(BuildContext themed) async {
    final t = await _ask(themed, 'Keep a win', 'Something you were glad you did');
    if (t == null || t.length < 2 || !themed.mounted) return;
    await _act(themed, () async => {'message': 'Kept as a win.', 'activityId': await _repo.keepWin(t)});
  }

  Future<void> _change(BuildContext themed, Json t) async {
    final title = await _ask(themed, 'Change it', 'How you will try it this week', initial: '${t['title']}');
    if (title == null || title.length < 2 || !themed.mounted) return;
    await _act(themed, () => _repo.decideTry('${t['id']}', 'CHANGE', title: title));
  }

  @override
  Widget build(BuildContext context) => YouPage(
        title: 'Your life',
        sub: 'Everything in one place. Nothing here needs doing.',
        loading: _d == null && _error == null,
        error: _d == null ? _error : null,
        onRetry: _load,
        onRefresh: _load,
        children: (themed, c) => [
          _vision(themed, c),
          ?_question(themed, c),
          AllyButton('Something to try', icon: Icons.lightbulb_outline_rounded, kind: AllyButtonKind.secondary, wide: true, onPressed: () => openTrySheet(themed, _repo, onChanged: _load)),
          AllyButton('Change my routine', icon: Icons.schedule_rounded, kind: AllyButtonKind.ghost, wide: true, onPressed: () => openRoutineSheet(themed, _repo)),
          if (_list('trying').isNotEmpty) _trying(themed, c),
          _areas(c),
          ?_phone(themed, c),
          if (_list('rules').isNotEmpty) _section(c, 'Your rules', [for (final r in _list('rules')) _line(c, '${r['title']}', r['topic'] == 'Other' ? null : '${r['topic']}')]),
          _ideas(themed, c),
          _wins(themed, c),
        ],
      );

  Widget _section(AllyColors c, String label, List<Widget> rows, {Widget? action}) => AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: AllyType.eyebrow(color: c.faint)),
          const SizedBox(height: Sp.x2),
          ...rows,
          ?action,
        ]),
      );

  Widget _line(AllyColors c, String text, String? sub) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.x2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: AllyType.body(color: c.ink)),
          if (sub != null) Text(sub, style: AllyType.small(color: c.faint)),
        ]),
      );

  Widget _vision(BuildContext themed, AllyColors c) {
    final text = (_d?['vision'] as Json?)?['text'] as String?;
    return Pressable(
      onTap: () => _editVision(themed),
      semanticLabel: text == null ? 'Add your picture' : 'Your picture: $text. Tap to change',
      child: AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Your picture', style: AllyType.eyebrow(color: c.faint)),
          const SizedBox(height: Sp.x1),
          Text(text ?? 'Where you want to be in a few years, in your words. Tap to write it.', style: AllyType.body(color: text == null ? c.muted : c.ink)),
        ]),
      ),
    );
  }

  /// The one thing worth asking now, if any: a lighter week, a routine that
  /// runs by itself, or a goal long quiet. "Not now" puts it away for this visit.
  Widget? _question(BuildContext themed, AllyColors c) {
    Widget card(String key, String line, String sub, List<(String, Future<Json> Function())> choices) => AllyCard(
          strong: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(line, style: AllyType.h2(color: c.ink)),
            const SizedBox(height: Sp.x1),
            Text(sub, style: AllyType.small(color: c.muted)),
            const SizedBox(height: Sp.x3),
            for (final (i, ch) in choices.indexed) ...[
              AllyButton(ch.$1, kind: i == 0 ? AllyButtonKind.main : AllyButtonKind.secondary, wide: true, onPressed: () => _act(themed, ch.$2)),
              const SizedBox(height: Sp.x2),
            ],
            AllyButton('Not now', kind: AllyButtonKind.ghost, wide: true, onPressed: () => setState(() => _later.add(key))),
          ]),
        );

    final wake = _wake;
    if (wake != null && !_later.contains('wake')) {
      return card(
        'wake',
        wake.title,
        wake.line,
        wake.kind == WakeCheckKind.held
            ? [('Good', () => _answerWake(wake, 'GOOD'))]
            : [
                ('Keep trying', () => _answerWake(wake, 'TRY')),
                ('Go slower: 30 minutes later', () => _answerWake(wake, 'SLOWER')),
                ('Go back to before', () => _answerWake(wake, 'BACK')),
              ],
      );
    }
    final lighter = _d?['lighter'] as Json?;
    if (lighter != null && !_later.contains('lighter')) {
      final changes = ((lighter['changes'] as List?) ?? const []).whereType<Json>();
      return card('lighter', '${lighter['line']}', changes.map((x) => '${x['name']}: ${_hm(asInt(x['from']))} → ${_hm(asInt(x['to']))}').join(' · '), [
        ('Make it lighter', _repo.lighterWeek),
      ]);
    }
    for (final f in _list('fading')) {
      final key = 'fade:${f['id']}';
      if (_later.contains(key)) continue;
      return card(key, '${f['title']} runs on its own now', 'Done on most days for two months. Stop reminding you? It stays a routine.', [
        ('Stop the reminder', () => _repo.fadeHabit('${f['id']}')),
      ]);
    }
    // A routine added lately that has found little room (RC7): asked once.
    for (final r in _list('rare')) {
      final key = 'rare:${r['id']}';
      if (_later.contains(key)) continue;
      return card(key, 'Keep ${r['title']}?', '${r['line']}', [
        ('Keep it', () => _repo.rareRoutine('${r['id']}', 'KEEP')),
        ('Let it go for now', () => _repo.rareRoutine('${r['id']}', 'LET_GO')),
      ]);
    }
    for (final g in _list('stillWant')) {
      final key = 'still:${g['id']}';
      if (_later.contains(key)) continue;
      return card(key, 'Still want this?', '${g['title']} (${g['areaName']}) has been quiet for a while. Any answer is fine.', [
        ('Yes, keep it', () => _repo.stillWant('${g['id']}', 'KEEP')),
        ('Rest the area for now', () => _repo.stillWant('${g['id']}', 'REST')),
        ('Let it go', () => _repo.stillWant('${g['id']}', 'LET_GO')),
      ]);
    }
    return null;
  }

  static String _hm(int m) => m < 60 ? '$m min' : (m % 60 == 0 ? '${m ~/ 60}h' : '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}');

  Widget _trying(BuildContext themed, AllyColors c) => _section(c, 'Trying now', [
        for (final t in _list('trying'))
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.x3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${t['line']}', style: AllyType.body(color: c.ink)),
              if (t['ready'] == true) ...[
                const SizedBox(height: Sp.x2),
                Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
                  AllyChip('Keep it', onTap: () => _act(themed, () => _repo.decideTry('${t['id']}', 'KEEP'))),
                  AllyChip('Change it', onTap: () => _change(themed, t)),
                  AllyChip('Drop it', onTap: () => _act(themed, () => _repo.decideTry('${t['id']}', 'DROP'))),
                ]),
              ],
            ]),
          ),
      ]);

  /// Steps, sleep and workouts the phone already knows; nothing typed.
  Widget? _phone(BuildContext themed, AllyColors c) {
    if (_health == 'unavailable') return null;
    if (_healthLines.isEmpty && (_health == 'granted' || _health == 'some')) return null;
    return _section(c, 'From your phone', [
      if (_healthLines.isEmpty)
        Text('Steps, sleep and workouts from Health Connect, without typing anything. Read only.', style: AllyType.body(color: c.muted))
      else
        for (final l in _healthLines) _line(c, l, null),
    ],
        action: _healthLines.isEmpty
            ? AllyButton('Use Health Connect', kind: AllyButtonKind.ghost, onPressed: () async {
                await Health.ask();
                await _loadHealth();
              })
            : null);
  }

  Widget _areas(AllyColors c) {
    final areas = _list('areas');
    if (areas.isEmpty) return _section(c, 'Your areas', [Text('Your areas show here once you add one in Areas.', style: AllyType.body(color: c.muted))]);
    return _section(c, 'Your areas', [
      for (final a in areas)
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.x3),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${a['name']}', style: AllyType.body(color: c.ink, w: FontWeight.w500)),
            if (a['progressLine'] != null) Text('${a['progressLine']}', style: AllyType.small(color: c.muted)),
            Text('${a['status']}', style: AllyType.small(color: c.faint)),
            if (a['latest'] != null) Text('${a['latest']}', style: AllyType.small(color: c.faint)),
          ]),
        ),
    ]);
  }

  Widget _ideas(BuildContext themed, AllyColors c) {
    final ideas = _list('ideas');
    return _section(
      c,
      'Ideas, parked',
      [
        if (ideas.isEmpty) Text('New ideas wait here, safe and out of the way. Or say "idea: …" in Talk.', style: AllyType.body(color: c.muted)),
        for (final i in ideas)
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.x3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('${i['title']}', style: AllyType.body(color: c.ink)),
              if (i['due'] == true) ...[
                Text('Its day to look again.', style: AllyType.small(color: c.muted)),
                const SizedBox(height: Sp.x2),
                Wrap(spacing: Sp.x2, runSpacing: Sp.x2, children: [
                  AllyChip('Make it a step', onTap: () => _act(themed, () => _repo.ideaAction('${i['id']}', 'STEP'))),
                  AllyChip('Park a month more', onTap: () => _act(themed, () => _repo.ideaAction('${i['id']}', 'LATER'))),
                  AllyChip('Let it go', onTap: () => _act(themed, () => _repo.ideaAction('${i['id']}', 'LET_GO'))),
                ]),
              ] else if (i['when'] != null)
                Text('Back ${i['when']}', style: AllyType.small(color: c.faint)),
            ]),
          ),
      ],
      action: AllyButton('Park an idea', kind: AllyButtonKind.ghost, onPressed: () => _park(themed)),
    );
  }

  Widget _wins(BuildContext themed, AllyColors c) {
    final wins = _list('wins');
    return _section(
      c,
      'Your wins',
      [
        if (wins.isEmpty) Text('Things you were glad you did. Keep one after anything you finish, or say "win: …".', style: AllyType.body(color: c.muted)),
        for (final w in wins) _line(c, '${w['title']}', '${w['when']}${w['topic'] == 'Other' ? '' : ' · ${w['topic']}'}'),
      ],
      action: AllyButton('Keep a win', kind: AllyButtonKind.ghost, onPressed: () => _win(themed)),
    );
  }
}
