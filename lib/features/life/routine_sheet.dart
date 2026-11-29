import 'package:flutter/material.dart';

import '../../core/api/api_exception.dart';
import '../../core/life/day_learning.dart';
import '../../core/life/wake_check.dart';
import '../today/day_shape.dart' show blocksForWeekday;
import '../../data/models/json.dart';
import '../../data/repositories/life_repository.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../../design/type.dart';
import '../places/now_cubit.dart' show placesRefresh;

/// A new day in one sentence (plan D2, RC1–RC12): "wake 5:55, run 6:15 Mon Wed
/// Fri, gym 6:50, cardio 20:30, lights out 23:00". Ally shows the day on one
/// card, says any honest problem once, and when bedtime is far from today it
/// sets the first 30-minute step and keeps the rest as a target. Undo puts the
/// old day back.
class RoutineSheet extends StatefulWidget {
  final LifeRepository repo;
  final String initialText;
  const RoutineSheet({super.key, required this.repo, this.initialText = ''});

  @override
  State<RoutineSheet> createState() => _RoutineSheetState();
}

class _RoutineSheetState extends State<RoutineSheet> {
  late final _text = TextEditingController(text: widget.initialText);
  Json? _day;
  bool _busy = false;
  String? _error;

  static const _dayNames = {'MON': 'Mon', 'TUE': 'Tue', 'WED': 'Wed', 'THU': 'Thu', 'FRI': 'Fri', 'SAT': 'Sat', 'SUN': 'Sun'};

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    setState(() => (_busy = true, _error = null));
    try {
      final d = await widget.repo.proposeRoutine(_text.text.trim());
      setState(() => _day = d);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static int _min(String hhmm) {
    final p = hhmm.split(':');
    return int.parse(p[0]) * 60 + int.parse(p[1]);
  }

  Future<void> _use() async {
    final d = _day!;
    final today = d['today'] as Json;
    setState(() => (_busy = true, _error = null));
    try {
      // The wake time before this change, for "Go back" if early mornings don't fit (wake_check.dart).
      int? before;
      try {
        final now = DateTime.now();
        final blocks = blocksForWeekday(await widget.repo.daySchedule(), now.weekday % 7);
        if (blocks.isNotEmpty) before = blocks.first.start;
      } catch (_) {}
      final r = await widget.repo.applyRoutine(
        text: _text.text.trim(),
        wake: '${today['wake']}',
        lightsOut: '${today['lightsOut']}',
        items: ((d['items'] as List?) ?? const []).whereType<Json>().toList(),
      );
      // In steps: bedtime (and wake with it) keep moving towards the new day.
      final target = d['target'] as String?;
      if (target != null) {
        final t = _min(target);
        await DayLearning.setTarget(t < 12 * 60 ? t + 24 * 60 : t);
        final wake = d['wake'] as String?;
        await DayLearning.setWakeTarget(wake == null ? null : _min(wake));
      }
      if (before != null) await WakeCheckStore.setBefore(before);
      placesRefresh.value++;
      if (mounted) Navigator.of(context).pop(r);
    } on ApiException catch (e) {
      setState(() => (_error = e.message, _busy = false));
    }
  }

  String _days(List days) => days.length == 7 ? 'every day' : days.map((x) => _dayNames['$x'] ?? '$x').join(', ');

  @override
  Widget build(BuildContext context) {
    final c = context.ac;
    final d = _day;
    if (d == null) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Change your routine', style: AllyType.h2(color: c.ink)),
        const SizedBox(height: Sp.x1),
        Text('Say the new day once, with times. Everything else stays as it is.', style: AllyType.body(color: c.muted)),
        const SizedBox(height: Sp.x3),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 6,
          maxLength: 4000,
          textCapitalization: TextCapitalization.sentences,
          style: AllyType.body(color: c.ink),
          decoration: const InputDecoration(hintText: 'Wake 6:00, walk 6:30 Mon Wed Fri, lights out 23:00', counterText: ''),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Sp.x3),
        AllyButton(_busy ? 'Reading…' : 'Show my new day', wide: true, onPressed: _busy || _text.text.trim().length < 6 ? null : _read),
        if (_error != null) ...[const SizedBox(height: Sp.x2), Text(_error!, style: AllyType.small(color: c.muted))],
      ]);
    }
    final items = ((d['items'] as List?) ?? const []).whereType<Json>().toList();
    final lines = ((d['lines'] as List?) ?? const []).map((x) => '$x').toList();
    final today = d['today'] as Json;
    final stepping = d['target'] != null;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Your new day', style: AllyType.h2(color: c.ink)),
      const SizedBox(height: Sp.x3),
      AllyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (d['wake'] != null) _row(c, '${d['wake']}', 'Wake'),
          for (final i in items) _row(c, '${i['time'] ?? ''}', '${i['title']}', sub: _days((i['days'] as List?) ?? const [])),
          if (d['lightsOut'] != null) _row(c, '${d['lightsOut']}', 'Lights out'),
        ]),
      ),
      for (final l in lines) Padding(padding: const EdgeInsets.only(top: Sp.x2), child: Text(l, style: AllyType.body(color: c.muted))),
      if (stepping) ...[
        const SizedBox(height: Sp.x2),
        Text('From today: up at ${today['wake']}, lights out at ${today['lightsOut']}. Then 30 minutes at a time.', style: AllyType.body(color: c.ink)),
      ],
      const SizedBox(height: Sp.x3),
      AllyButton(_busy ? 'One moment…' : 'Use this', wide: true, onPressed: _busy ? null : _use),
      AllyButton('Change something', kind: AllyButtonKind.ghost, wide: true, onPressed: _busy ? null : () => setState(() => _day = null)),
      if (_error != null) Text(_error!, style: AllyType.small(color: c.muted)),
    ]);
  }

  Widget _row(AllyColors c, String time, String title, {String? sub}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.x1),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 56, child: Text(time, style: AllyType.num(color: c.muted))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AllyType.body(color: c.ink)),
              if (sub != null) Text(sub, style: AllyType.small(color: c.faint)),
            ]),
          ),
        ]),
      );
}

/// Opens the sheet; "Your new day is set" with Undo when used.
Future<void> openRoutineSheet(BuildContext context, LifeRepository repo, {String text = ''}) async {
  final r = await showAllySheet<Json>(context, builder: (_) => RoutineSheet(repo: repo, initialText: text));
  if (r == null || !context.mounted) return;
  final undo = r['activityId'] as String?;
  showAllyToast(context, '${r['message'] ?? 'Your new day is set.'}',
      onUndo: undo == null
          ? null
          : () async {
              try {
                await repo.undo(undo);
                await DayLearning.setTarget(null);
                await DayLearning.setWakeTarget(null);
                placesRefresh.value++;
              } on ApiException catch (e) {
                if (context.mounted) showAllyToast(context, e.message);
              }
            });
}

/// "From tomorrow: …", "new routine: …", "change my routine": opens the sheet from Talk.
bool routineAsked(String text) => RegExp(r'^(?:from tomorrow|new routine|my new (?:day|routine)|change my routine)\b', caseSensitive: false).hasMatch(text.trim());
